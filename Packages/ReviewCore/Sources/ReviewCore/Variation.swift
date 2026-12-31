import ChessKit

/// A line of moves *you* play on the board, branching off the game at some position.
///
/// This is the "what if I'd played this instead?" sandbox. It's a value type with plain
/// data in and out, so the rules (legal moves, cutting the line when you go back and play
/// something else) are tested here rather than buried in a view.
public struct Variation: Hashable, Sendable {
  public struct Step: Hashable, Sendable, Identifiable {
    public var index: Int
    public var san: String
    public var uci: String
    public var side: Side
    public var fenBefore: String
    public var fenAfter: String
    public var id: Int { index }
  }

  /// The position the variation branches from.
  public let startFEN: String
  public private(set) var steps: [Step] = []
  /// -1 = at `startFEN`, otherwise the step currently shown.
  public private(set) var cursor: Int = -1

  public init(startFEN: String) { self.startFEN = startFEN }

  /// The position currently shown.
  public var fen: String { steps.indices.contains(cursor) ? steps[cursor].fenAfter : startFEN }
  public var current: Step? { steps.indices.contains(cursor) ? steps[cursor] : nil }

  /// Squares the piece on `square` can legally move to, if it belongs to the side to move.
  public func targets(from square: Square) -> [Square] {
    guard let position = Position(fen: fen),
          position.piece(at: square)?.color == position.sideToMove else { return [] }
    return Board(position: position).legalMoves(forPieceAt: square)
  }

  /// Does moving `from` → `to` promote a pawn? (The UI asks which piece; default queen.)
  public func isPromotion(from: Square, to: Square) -> Bool {
    guard let p = Position(fen: fen)?.piece(at: from), p.kind == .pawn else { return false }
    return to.rank.value == (p.color == .white ? 8 : 1)
  }

  /// Plays a move from the current position. If you'd stepped back, everything after the
  /// cursor is replaced, like typing over text. Returns nil if the move isn't legal.
  @discardableResult
  public mutating func play(from: Square, to: Square, promotion: Piece.Kind = .queen) -> Step? {
    var uci = from.notation + to.notation
    if isPromotion(from: from, to: to) {
      let letter: String = switch promotion {
      case .knight: "n"
      case .bishop: "b"
      case .rook: "r"
      default: "q"
      }
      uci += letter
    }
    return play(uci: uci)
  }

  @discardableResult
  public mutating func play(uci: String) -> Step? {
    let before = fen
    guard let position = Position(fen: before),
          let (move, next) = MoveApplier.apply(uci, to: position) else { return nil }
    // Playing the move that's already next just steps forward (keeps the rest of the line).
    if steps.indices.contains(cursor + 1), steps[cursor + 1].uci == uci {
      cursor += 1
      return steps[cursor]
    }
    steps = Array(steps.prefix(cursor + 1))
    let step = Step(index: steps.count, san: move.san, uci: uci, side: move.piece.color,
                    fenBefore: before, fenAfter: next.fen)
    steps.append(step)
    cursor = step.index
    return step
  }

  public mutating func seek(_ index: Int) {
    cursor = min(max(index, -1), steps.count - 1)
  }

  /// "12. Nf3 Nc6 13. Bb5" style text for showing or sharing the line.
  public var movetext: String {
    guard let first = steps.first, let start = Position(fen: startFEN) else { return "" }
    var number = start.clock.fullmoves
    var parts: [String] = []
    if first.side == .black { parts.append("\(number)...") }
    for step in steps {
      if step.side == .white { parts.append("\(number).") }
      parts.append(step.san)
      if step.side == .black { number += 1 }
    }
    return parts.joined(separator: " ")
  }
}
