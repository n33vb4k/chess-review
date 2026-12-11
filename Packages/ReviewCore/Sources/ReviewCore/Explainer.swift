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
    /// The side the person using the app played, if known (from their username).
    public var userSide: Side? = nil
  }

  /// Material counts are always from the user's side when known (so "+3" is good for
  /// *you*), otherwise from the side that moved.
  static func perspective(_ input: Input) -> Side { input.userSide ?? input.ply.side }

  /// Sentences say "you" for the user. If the user is unknown, both sides are named by colour.
  static func voice(_ input: Input) -> Voice { Voice(user: input.userSide) }

  /// Material change at the end of a line, from the *mover's* point of view.
  static func moverNet(_ line: Line?, _ input: Input) -> Int {
    let net = line?.steps.last?.materialSwing ?? 0
    return perspective(input) == input.ply.side ? net : -net
  }

  public static func explain(_ input: Input) -> Explanation {
    let playedBest = input.before.bestMove == input.ply.uci
    let side = perspective(input), v = voice(input)
    let mover = input.ply.side

    // What happens after the played move. It starts *with* that move, so any material
    // grabbed is counted too, and it lines up with the best line for a fair comparison.
    let playedLine = LineNarrator.narrate(
      fen: input.ply.fenBefore, uci: [input.ply.uci] + (input.after.lines.first?.pv ?? []),
      perspective: side, voice: v)

    // What the engine wanted instead.
    var bestLine: Line?
    if !playedBest, let pv = input.before.lines.first?.pv {
      bestLine = LineNarrator.narrate(fen: input.ply.fenBefore, uci: pv, perspective: side, voice: v)
    }

    var reasons: [String] = []
    let bestSAN = bestLine?.steps.first?.san

    switch input.classification {
    case .brilliant:
      reasons.append("\(v.subject(mover)) \(v.verb(mover, "offer")) material here, and it works: it can't be taken safely.")
      if let playedLine { reasons.append(playedLine.summary) }
    case .great:
      reasons.append("This was the only move that keeps \(v.own(mover)) advantage. Everything else was clearly worse.")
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
    let mover = input.ply.side
    let them = mover.opposite
    let v = voice(input)

    // 1. Checkmate threats trump everything.
    if let n = input.evalAfter.mateIn(for: them) {
      reasons.append(n == 1
        ? "This allows checkmate in one."
        : "This allows a forced checkmate in \(n) moves.")
    }
    if let n = input.before.score.mateIn(for: mover), input.evalAfter.mateIn(for: mover) == nil {
      reasons.append(n == 1
        ? "\(v.subject(mover)) had checkmate in one here and missed it."
        : "\(v.subject(mover)) had a forced checkmate in \(n) here and missed it.")
    }

    // 2. Tactical explanation of the opponent's reply, confirmed by the engine line.
    if let line = playedLine, let first = line.steps.dropFirst().first, moverNet(line, input) < 0 {
      reasons += tacticReasons(input, line: line, firstReply: first)
      reasons.append(line.summary)
    }

    // 3. What should have been played, and what it achieves.
    if let best = bestLine, let first = best.steps.first {
      var s = "Better was \(first.san)."
      // Mate beats material: say that first.
      if let n = input.before.score.mateIn(for: mover) {
        s += n == 1 ? " It's checkmate." : " It leads to a forced checkmate in \(n)."
      } else if moverNet(best, input) > 0 {
        s += " " + best.summary
      }
      reasons.append(s)
    }

    // 4. Nothing concrete? Say so honestly instead of inventing a tactic.
    if reasons.count <= 1, moverNet(playedLine, input) >= 0, input.evalAfter.mateIn(for: them) == nil {
      reasons.insert(
        "Nothing is lost straight away. The engine's evaluation drops from \(input.before.score.label) to \(input.evalAfter.label) "
        + "because of the longer-term position (piece activity, king safety or pawn structure). Play through both lines to compare.",
        at: 0)
    }
    return reasons
  }

  static func tacticReasons(_ input: Input, line: Line, firstReply: LineStep) -> [String] {
    var reasons: [String] = []
    guard let afterMove = BoardGeometry(fen: input.ply.fenAfter),
          let afterReply = BoardGeometry(fen: firstReply.fenAfter) else { return reasons }
    let mover = input.ply.side
    let v = voice(input)
    let replyTo = Square(String(firstReply.uci.dropFirst(2).prefix(2)))

    // Did the reply simply take something left loose?
    if let victim = afterMove.piece(at: replyTo), victim.color == mover, afterMove.isLoose(victim) {
      let movedIt = input.ply.uci.dropFirst(2).prefix(2) == firstReply.uci.dropFirst(2).prefix(2)
      let defended = !afterMove.attackers(of: replyTo, by: mover).isEmpty
      reasons.append(movedIt
        ? "\(v.subject(mover)) moved \(v.own(mover)) \(victim.kind.name) to \(replyTo.notation), where it can be taken\(defended ? " for less than it's worth" : " for free")."
        : "\(v.Poss(mover)) \(victim.kind.name) on \(replyTo.notation) is left \(defended ? "under-protected" : "undefended"), and \(firstReply.san) takes it.")
      return reasons
    }

    // A fork: the replying piece attacks two valuable pieces at once.
    if let attacker = afterReply.piece(at: replyTo) {
      let targets = afterReply.valuableTargets(of: attacker)
      if targets.count >= 2 {
        let names = targets.map { "\(v.poss(mover)) \($0.kind.name)" }
        reasons.append("\(firstReply.san) is a fork: it attacks \(LineNarrator.joined(names)) at once, and \(v.subj(mover)) can only deal with one.")
        return reasons
      }
    }

    if firstReply.narration.hasSuffix("Check.") {
      reasons.append("\(firstReply.san) comes with check, so \(v.subj(mover)) \(v.verb(mover, "don't")) get time to save everything.")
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
    guard let line, moverNet(line, input) > 0 else { return nil }
    return line.summary
  }
}
