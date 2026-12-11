import ChessKit

/// Turns a raw engine line (UCI moves) into steps a human can follow:
/// SAN, a sentence per move, and a running material count.
///
/// This exists because "you lose a knight and a pawn" is meaningless if you can't see
/// *how*. Every step says who takes what, and the material counter shows the moment
/// the loss actually happens.
public enum LineNarrator {

  /// Convenience: count material for `you`, and call that side "you".
  public static func narrate(fen: String, uci: [String], you: Side, maxPlies: Int = 10) -> Line? {
    narrate(fen: fen, uci: uci, perspective: you, voice: Voice(user: you), maxPlies: maxPlies)
  }

  /// - Parameters:
  ///   - perspective: whose material the running count is for (+3 = good for that side).
  ///   - voice: who is "you" in the sentences.
  ///   - maxPlies: hard cap on how much of the engine line to look at.
  public static func narrate(fen: String, uci: [String], perspective you: Side, voice: Voice, maxPlies: Int = 10) -> Line? {
    guard var position = Position(fen: fen), !uci.isEmpty else { return nil }
    let startBalance = balance(BoardGeometry(position), for: you)

    var steps: [LineStep] = []
    // What each step took from whom, so the summary can match the (trimmed) steps.
    var lostAt: [[Piece.Kind]] = [], wonAt: [[Piece.Kind]] = []
    var mateBy: Side?

    for (i, lan) in uci.prefix(maxPlies).enumerated() {
      guard let (move, next) = MoveApplier.apply(lan, to: position) else { break }
      let geo = BoardGeometry(next)
      let mover = move.piece.color
      let swing = balance(geo, for: you) - startBalance

      var sentence = describe(move, mover: mover, voice: voice)
      var lost: [Piece.Kind] = [], won: [Piece.Kind] = []
      if case .capture(let victim) = move.result {
        if victim.color == you { lost.append(victim.kind) } else { won.append(victim.kind) }
      }
      lostAt.append(lost); wonAt.append(won)
      if move.checkState == .checkmate {
        sentence += " Checkmate."
        mateBy = mover
      } else if move.checkState == .check {
        sentence += " Check."
      } else {
        // Point out a fork: the moved piece now hits two or more valuable pieces.
        let landed = Piece(move.promotedPiece?.kind ?? move.piece.kind, color: mover, square: move.end)
        let targets = geo.valuableTargets(of: landed)
        if targets.count >= 2 {
          let names = targets.map { "\(voice.poss($0.color)) \($0.kind.name)" }
          sentence += " It attacks \(joined(names)) at the same time."
        }
      }

      steps.append(LineStep(
        index: i, san: move.san, uci: lan, side: mover,
        fenAfter: next.fen, narration: sentence,
        materialSwing: swing, isKeyMoment: false
      ))
      position = next
      if mateBy != nil { break }
    }
    guard !steps.isEmpty else { return nil }

    // Stop the story once the material has settled, so a 20-move engine line becomes
    // the 3–6 moves that actually matter. Keep at least two moves for context.
    if mateBy == nil, let lastChange = lastMaterialChange(steps) {
      steps = Array(steps.prefix(max(lastChange + 1, 2)))
    } else if mateBy == nil {
      steps = Array(steps.prefix(4))
    }
    markKeyMoment(&steps, you: you)

    let youLost = lostAt.prefix(steps.count).flatMap { $0 }
    let youWon = wonAt.prefix(steps.count).flatMap { $0 }
    return Line(startFEN: fen, steps: steps, summary: summary(
      lost: youLost, won: youWon,
      net: steps.last?.materialSwing ?? 0, mateBy: mateBy, side: you, voice: voice, plies: steps.count))
  }

  // MARK: - Helpers

  static func balance(_ geo: BoardGeometry, for side: Side) -> Int {
    geo.material(of: side) - geo.material(of: side.opposite)
  }

  static func describe(_ move: Move, mover: Side, voice: Voice) -> String {
    var s = "\(voice.subject(mover)) \(voice.verb(mover, "play")) \(move.san)"
    switch move.result {
    case .capture(let victim):
      s += ", taking \(voice.poss(victim.color)) \(victim.kind.name)."
    case .castle:
      s += ", castling."
    case .move:
      s += "."
    }
    if let promo = move.promotedPiece {
      s.removeLast()
      s += " and promotes to a \(promo.kind.name)."
    }
    return s
  }

  static func lastMaterialChange(_ steps: [LineStep]) -> Int? {
    var last: Int?
    var previous = 0
    for step in steps {
      if step.materialSwing != previous { last = step.index }
      previous = step.materialSwing
    }
    return last
  }

  /// The key moment is the single move that matters most *for the line's outcome*:
  /// in a line where you end up losing material, the biggest drop against you, not
  /// whichever capture happened to be largest (that's often just a recapture).
  static func markKeyMoment(_ steps: inout [LineStep], you: Side) {
    if steps.last?.narration.hasSuffix("Checkmate.") == true {
      steps[steps.count - 1].isKeyMoment = true
      return
    }
    let net = steps.last?.materialSwing ?? 0
    var best: (index: Int, score: Int)?
    var previous = 0
    for step in steps {
      let delta = step.materialSwing - previous
      // Rank by movement in the direction of the final result.
      let score = net < 0 ? -delta : net > 0 ? delta : abs(delta)
      if score > 0, score >= (best?.score ?? 0) { best = (step.index, score) }
      previous = step.materialSwing
    }
    if let best { steps[best.index].isKeyMoment = true }
  }

  static func summary(lost: [Piece.Kind], won: [Piece.Kind], net: Int, mateBy: Side?, side: Side, voice: Voice, plies: Int) -> String {
    let who = voice.subj(side)
    if let mateBy {
      return mateBy == side ? "This line ends in checkmate for \(who)." : "This line ends with \(who) getting checkmated."
    }
    let moves = plies == 1 ? "1 move" : "\(plies) moves"
    func list(_ kinds: [Piece.Kind]) -> String { joined(countedNames(kinds)) }
    if net < 0 {
      var s = "Over the next \(moves) \(who) \(voice.verb(side, "lose")) \(list(lost))"
      if !won.isEmpty { s += " and only \(voice.verb(side, "get")) \(list(won)) back" }
      return s + " (net −\(-net))."
    }
    if net > 0 {
      var s = "Over the next \(moves) \(who) \(voice.verb(side, "win")) \(list(won))"
      if !lost.isEmpty { s += " for \(list(lost))" }
      return s + " (net +\(net))."
    }
    if !lost.isEmpty || !won.isEmpty { return "Pieces get traded, but material stays level." }
    return "No material changes hands in this line."
  }

  static func countedNames(_ kinds: [Piece.Kind]) -> [String] {
    let order: [Piece.Kind] = [.queen, .rook, .bishop, .knight, .pawn]
    return order.compactMap { kind in
      let n = kinds.filter { $0 == kind }.count
      guard n > 0 else { return nil }
      return n == 1 ? "a \(kind.name)" : "\(n) \(kind.name)s"
    }
  }

  static func joined(_ parts: [String]) -> String {
    switch parts.count {
    case 0: return "nothing"
    case 1: return parts[0]
    default: return parts.dropLast().joined(separator: ", ") + " and " + parts.last!
    }
  }
}
