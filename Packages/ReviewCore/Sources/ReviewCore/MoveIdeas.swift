import ChessKit

/// Says what a move is *trying to do*, in one plain sentence: "develops the knight and
/// attacks the pawn on e5", "castles, getting the king to safety".
///
/// The grading tells you *how good* a move was; this tells you *what it was for*. Coaches
/// talk about ideas first, and a beginner can follow "this attacks your queen" far more
/// easily than "+1.4". It's computed from the two positions alone (no engine), so it
/// works for old saved reviews and for moves you try yourself in the sandbox.
///
/// Like the Explainer, it only states things that are true on the board right after the
/// move (a new attack, a check, a capture). It doesn't guess at long-term plans.
public enum MoveIdeas {

  /// One sentence about the move `uci` played from `fen`, or nil if it can't be played.
  /// - Parameters:
  ///   - previousUCI: the move just before this one, if known (used to spot "taking back").
  ///   - voice: who is "you" (see `Voice`).
  public static func describe(fen: String, uci: String, previousUCI: String? = nil, voice: Voice) -> String? {
    guard let before = Position(fen: fen),
          let (move, after) = MoveApplier.apply(uci, to: before) else { return nil }
    let side = move.piece.color
    let recapture = previousUCI.map { $0.dropFirst(2).prefix(2) == uci.dropFirst(2).prefix(2) } ?? false
    let ideas = ideas(move: move, before: BoardGeometry(before), after: BoardGeometry(after), recapture: recapture, voice: voice)
    guard !ideas.isEmpty else { return nil }
    let subject = voice.subject(side)
    // "You develop the knight and attack the pawn on e5." reads well; but when the first
    // idea already has a clause ("…, but the knight can be taken"), a second sentence is clearer.
    if ideas.count >= 2, ideas[0].contains(",") {
      return "\(subject) \(ideas[0]). \(subject) also \(ideas[1])."
    }
    return "\(subject) \(LineNarrator.joined(Array(ideas.prefix(2))))."
  }

  /// Short verb phrases ("develop the knight", "attack the queen on d8"), most important first.
  static func ideas(move: Move, before: BoardGeometry, after: BoardGeometry, recapture: Bool, voice: Voice) -> [String] {
    let side = move.piece.color
    let them = side.opposite
    let kind = move.promotedPiece?.kind ?? move.piece.kind
    let v: (String) -> String = { voice.verb(side, $0) }
    var out: [String] = []

    if move.checkState == .checkmate { return ["\(v("deliver")) checkmate"] }

    // What happened on the move itself.
    switch move.result {
    case .castle:
      out.append("\(v("castle")), getting \(voice.own(side)) king to safety and bringing a rook toward the centre")
    case .capture(let victim):
      if recapture {
        out.append("\(v("take")) back the \(victim.kind.name)")
      } else if after.isLoose(Piece(kind, color: side, square: move.end)),
                BoardGeometry.value(kind) > BoardGeometry.value(victim.kind) {
        out.append("\(v("grab")) the \(victim.kind.name), but the \(kind.name) can be taken there")
      } else if before.attackers(of: move.end, by: them).isEmpty {
        out.append("\(v("win")) a free \(victim.kind.name)")
      } else {
        out.append("\(v("capture")) the \(victim.kind.name)")
      }
    case .move:
      if let promo = move.promotedPiece {
        out.append("\(v("promote")) to a \(promo.kind.name)")
      } else if isDevelopment(move) {
        out.append("\(v("develop")) the \(kind.name)")
      } else if kind == .pawn, ["d4", "e4", "d5", "e5", "c4", "c5"].contains(move.end.notation) {
        out.append("\(v("claim")) space in the centre")
      }
    }

    if move.checkState == .check {
      out.append("\(v("give")) check")
      return out
    }

    // New threats: enemy pieces the moved piece now attacks that it didn't before, and that
    // are worth attacking (undefended, or worth more than the attacker).
    let landed = Piece(kind, color: side, square: move.end)
    let threatened = after.attacks(from: landed)
      .compactMap { after.piece(at: $0) }
      .filter { $0.color == them && $0.kind != .king }
      .filter { target in
        after.attackers(of: target.square, by: them).isEmpty
          || BoardGeometry.value(target.kind) > BoardGeometry.value(kind)
      }
      .sorted { BoardGeometry.value($0.kind) > BoardGeometry.value($1.kind) }
    if threatened.count >= 2 {
      let names = threatened.prefix(2).map { "the \($0.kind.name) on \($0.square.notation)" }
      out.append("\(v("attack")) \(LineNarrator.joined(names)) at once")
    } else if let t = threatened.first {
      out.append("\(v("attack")) the \(t.kind.name) on \(t.square.notation)")
    }

    // Did it rescue a piece that was hanging? (It moved, or it now defends one.)
    if out.isEmpty || threatened.isEmpty {
      let movedPieceWasLoose = before.piece(at: move.start).map(before.isLoose) ?? false
      if movedPieceWasLoose, !after.isLoose(landed) {
        out.append("\(v("move")) \(voice.own(side)) \(kind.name) out of danger")
      } else if let saved = before.position.pieces.first(where: {
        $0.color == side && $0.square != move.start && before.isLoose($0)
          && after.piece(at: $0.square) == $0 && !after.isLoose($0)
      }) {
        out.append("\(v("protect")) \(voice.own(side)) \(saved.kind.name) on \(saved.square.notation)")
      }
    }
    return out
  }

  /// A knight or bishop leaving its starting rank for the first time.
  static func isDevelopment(_ move: Move) -> Bool {
    guard [.knight, .bishop].contains(move.piece.kind) else { return false }
    let home = move.piece.color == .white ? 1 : 8
    return move.start.rank.value == home && move.end.rank.value != home
  }
}
