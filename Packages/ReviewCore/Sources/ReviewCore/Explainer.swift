import ChessKit

/// Builds the "why" for a move.
///
/// Rule: **only say what the engine's lines prove.** Static pattern-spotting (loose
/// pieces, forks) is used to *word* the explanation, but a reason only appears if the
/// engine line actually plays it out. That keeps explanations honest, which matters
/// more than sounding clever. See docs/decisions/0005-explanations.md.
public enum Explainer {

  public struct Input: Sendable {
    public var ply: Ply
    public var classification: Classification
    public var before: PositionAnalysis     // analysis of the position the move was played in
    public var after: PositionAnalysis      // analysis of the position after the move
    public var evalAfter: Score
  }

  public static func explain(_ input: Input) -> Explanation {
    let you = input.ply.side
    let playedBest = input.before.bestMove == input.ply.uci

    // What happens after the played move. It starts *with* your move, so any material you
    // grabbed is counted too, and it lines up with the best line for a fair comparison.
    let playedLine = LineNarrator.narrate(
      fen: input.ply.fenBefore, uci: [input.ply.uci] + (input.after.lines.first?.pv ?? []), you: you)

    // What the engine wanted instead.
    var bestLine: Line?
    if !playedBest, let pv = input.before.lines.first?.pv {
      bestLine = LineNarrator.narrate(fen: input.ply.fenBefore, uci: pv, you: you)
    }

    var reasons: [String] = []
    let bestSAN = bestLine?.steps.first?.san

    switch input.classification {
    case .brilliant:
      reasons.append("You offer material here, and it works: the opponent can't take it safely.")
      if let playedLine { reasons.append(playedLine.summary) }
    case .great:
      reasons.append("This was the only move that keeps your advantage. Everything else was clearly worse.")
    case .best:
      if let gain = gainReason(input, line: playedLine) { reasons.append(gain) }
    case .excellent, .good:
      if let bestSAN { reasons.append("\(bestSAN) was slightly more precise, but this is fine.") }
    case .inaccuracy, .mistake, .miss, .blunder:
      reasons += errorReasons(input, playedLine: playedLine, bestLine: bestLine)
    }

    return Explanation(
      headline: headline(input.ply, input.classification),
      reasons: reasons,
      playedLine: playedLine,
      bestLine: bestLine
    )
  }

  static func headline(_ ply: Ply, _ c: Classification) -> String {
    switch c {
    case .best: "\(ply.san) is best"
    case .brilliant, .great, .excellent, .good: "\(ply.san) is \(article(c)) \(c.rawValue) move"
    case .miss: "\(ply.san) misses a chance"
    default: "\(ply.san) is \(article(c)) \(c.rawValue)"
    }
  }

  static func article(_ c: Classification) -> String {
    [.excellent, .inaccuracy].contains(c) ? "an" : "a"
  }

  // MARK: - Why was this bad?

  static func errorReasons(_ input: Input, playedLine: Line?, bestLine: Line?) -> [String] {
    var reasons: [String] = []
    let you = input.ply.side
    let them = you.opposite

    // 1. Checkmate threats trump everything.
    if let n = input.evalAfter.mateIn(for: them) {
      reasons.append(n == 1
        ? "This allows checkmate in one."
        : "This allows a forced checkmate in \(n) moves.")
    }
    if let n = input.before.score.mateIn(for: you), input.evalAfter.mateIn(for: you) == nil {
      reasons.append(n == 1
        ? "You had checkmate in one here and missed it."
        : "You had a forced checkmate in \(n) here and missed it.")
    }

    // 2. Tactical explanation of the opponent's reply, confirmed by the engine line.
    if let line = playedLine, let first = line.steps.dropFirst().first, line.steps.last.map({ $0.materialSwing < 0 }) == true {
      reasons += tacticReasons(input, line: line, firstReply: first)
      reasons.append(line.summary)
    }

    // 3. What you should have done, and what it achieves.
    if let best = bestLine, let first = best.steps.first {
      var s = "Better was \(first.san)."
      // Mate beats material: say that first.
      if let n = input.before.score.mateIn(for: you) {
        s += n == 1 ? " It's checkmate." : " It leads to a forced checkmate in \(n)."
      } else if let net = best.steps.last?.materialSwing, net > 0 {
        s += " " + best.summary
      }
      reasons.append(s)
    }

    // 4. Nothing concrete? Say so honestly instead of inventing a tactic.
    if reasons.count <= 1, playedLine?.steps.last?.materialSwing ?? 0 >= 0, input.evalAfter.mateIn(for: them) == nil {
      reasons.insert(
        "Nothing is lost straight away. The engine's evaluation drops from \(input.before.score.label) to \(input.evalAfter.label) "
        + "because of the longer-term position (piece activity, king safety or pawn structure). Play through both lines to compare.",
        at: 0)
    }
    return reasons
  }

  static func tacticReasons(_ input: Input, line: Line, firstReply: LineStep) -> [String] {
    var reasons: [String] = []
    guard let afterYourMove = BoardGeometry(fen: input.ply.fenAfter),
          let afterReply = BoardGeometry(fen: firstReply.fenAfter) else { return reasons }
    let you = input.ply.side
    let replyTo = Square(String(firstReply.uci.dropFirst(2).prefix(2)))

    // Did the reply simply take something you left loose?
    if let victim = afterYourMove.piece(at: replyTo), victim.color == you, afterYourMove.isLoose(victim) {
      let movedIt = input.ply.uci.dropFirst(2).prefix(2) == firstReply.uci.dropFirst(2).prefix(2)
      let defended = !afterYourMove.attackers(of: replyTo, by: you).isEmpty
      reasons.append(movedIt
        ? "You moved your \(victim.kind.name) to \(replyTo.notation), where it can be taken\(defended ? " for less than it's worth" : " for free")."
        : "Your \(victim.kind.name) on \(replyTo.notation) is left \(defended ? "under-protected" : "undefended"), and \(firstReply.san) takes it.")
      return reasons
    }

    // A fork: the replying piece attacks two of your valuable pieces at once.
    if let attacker = afterReply.piece(at: replyTo) {
      let targets = afterReply.valuableTargets(of: attacker)
      if targets.count >= 2 {
        let names = targets.map { $0.kind == .king ? "your king" : "your \($0.kind.name)" }
        reasons.append("\(firstReply.san) is a fork: it attacks \(LineNarrator.joined(names)) at once, and you can only deal with one.")
        return reasons
      }
    }

    if firstReply.narration.hasSuffix("Check.") {
      reasons.append("\(firstReply.san) comes with check, so you don't get time to save everything.")
    }

    // Otherwise, point at the key moment in the line.
    if reasons.isEmpty, let key = line.steps.first(where: \.isKeyMoment), key.index > 1 {
      reasons.append("The damage comes \(key.index) moves later: \(key.narration)")
    }
    return reasons
  }

  // MARK: - Why was this good?

  static func gainReason(_ input: Input, line: Line?) -> String? {
    if let n = input.evalAfter.mateIn(for: input.ply.side) {
      return "This keeps a forced checkmate in \(n) on the board."
    }
    guard let line, let net = line.steps.last?.materialSwing, net > 0 else { return nil }
    return line.summary
  }
}
