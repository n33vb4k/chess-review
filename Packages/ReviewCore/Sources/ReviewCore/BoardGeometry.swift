import ChessKit

/// Lightweight "who attacks what" calculations used by the explainer.
///
/// ChessKit validates moves but keeps its attack tables internal, so we compute
/// attacks ourselves from the piece list. This ignores pins (a pinned piece still
/// "attacks"); that's fine for explanations, because we only state a tactic when the
/// engine's line confirms it actually happens.
public struct BoardGeometry: Sendable {
  public let position: Position
  private var grid: [Piece?] = Array(repeating: nil, count: 64)

  public init(_ position: Position) {
    self.position = position
    for p in position.pieces { grid[Self.idx(p.square)] = p }
  }

  public init?(fen: String) {
    guard let p = Position(fen: fen) else { return nil }
    self.init(p)
  }

  // MARK: Coordinates

  static func idx(_ s: Square) -> Int { (s.rank.value - 1) * 8 + (s.file.number - 1) }

  static func square(file: Int, rank: Int) -> Square? {
    guard (0..<8).contains(file), (0..<8).contains(rank) else { return nil }
    return Square("\(Array("abcdefgh")[file])\(rank + 1)")
  }

  public func piece(at s: Square) -> Piece? { grid[Self.idx(s)] }

  // MARK: Values

  public static func value(_ kind: Piece.Kind) -> Int {
    switch kind {
    case .pawn: 1
    case .knight, .bishop: 3
    case .rook: 5
    case .queen: 9
    case .king: 0
    }
  }

  public func material(of side: Side) -> Int {
    position.pieces.filter { $0.color == side }.map { Self.value($0.kind) }.reduce(0, +)
  }

  // MARK: Attacks

  /// Squares this piece attacks (pawns: diagonal captures only).
  public func attacks(from piece: Piece) -> [Square] {
    let f = piece.square.file.number - 1, r = piece.square.rank.value - 1
    var result: [Square] = []
    func step(_ df: Int, _ dr: Int) {
      if let s = Self.square(file: f + df, rank: r + dr) { result.append(s) }
    }
    func ray(_ df: Int, _ dr: Int) {
      var cf = f + df, cr = r + dr
      while let s = Self.square(file: cf, rank: cr) {
        result.append(s)
        if grid[Self.idx(s)] != nil { break }
        cf += df; cr += dr
      }
    }
    switch piece.kind {
    case .pawn:
      let dir = piece.color == .white ? 1 : -1
      step(-1, dir); step(1, dir)
    case .knight:
      for (a, b) in [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)] { step(a, b) }
    case .king:
      for a in -1...1 { for b in -1...1 where a != 0 || b != 0 { step(a, b) } }
    case .bishop:
      for (a, b) in [(1, 1), (1, -1), (-1, 1), (-1, -1)] { ray(a, b) }
    case .rook:
      for (a, b) in [(1, 0), (-1, 0), (0, 1), (0, -1)] { ray(a, b) }
    case .queen:
      for (a, b) in [(1, 1), (1, -1), (-1, 1), (-1, -1), (1, 0), (-1, 0), (0, 1), (0, -1)] { ray(a, b) }
    }
    return result
  }

  /// Pieces of `side` that attack `square`, cheapest first.
  public func attackers(of square: Square, by side: Side) -> [Piece] {
    position.pieces
      .filter { $0.color == side && attacks(from: $0).contains(square) }
      .sorted { Self.value($0.kind) < Self.value($1.kind) }
  }

  public func isInCheck(_ side: Side) -> Bool {
    guard let king = position.pieces.first(where: { $0.kind == .king && $0.color == side }) else { return false }
    return !attackers(of: king.square, by: side.opposite).isEmpty
  }

  /// A piece is "loose" if the opponent can win material by taking it:
  /// it's attacked and either undefended, or attacked by something cheaper.
  public func isLoose(_ piece: Piece) -> Bool {
    guard piece.kind != .king else { return false }
    let enemies = attackers(of: piece.square, by: piece.color.opposite)
    guard let cheapest = enemies.first else { return false }
    let defenders = attackers(of: piece.square, by: piece.color)
    return defenders.isEmpty || Self.value(cheapest.kind) < Self.value(piece.kind)
  }

  /// Valuable enemy pieces (≥ minor piece, or the king) that `piece` attacks.
  public func valuableTargets(of piece: Piece) -> [Piece] {
    attacks(from: piece)
      .compactMap { self.piece(at: $0) }
      .filter { $0.color != piece.color && ($0.kind == .king || Self.value($0.kind) >= 3) }
  }

  /// Has the side to move no legal moves? Returns the game result if so.
  public func gameOverResult() -> Score? {
    let side = position.sideToMove
    let board = Board(position: position)
    let hasMove = position.pieces.contains { $0.color == side && !board.legalMoves(forPieceAt: $0.square).isEmpty }
    if hasMove { return position.hasInsufficientMaterial ? .gameOver(winner: nil) : nil }
    return isInCheck(side) ? .gameOver(winner: side.opposite) : .gameOver(winner: nil)
  }
}

// MARK: - Wording helpers

public extension Piece.Kind {
  var name: String {
    switch self {
    case .pawn: "pawn"
    case .knight: "knight"
    case .bishop: "bishop"
    case .rook: "rook"
    case .queen: "queen"
    case .king: "king"
    }
  }
}

public extension Side {
  var name: String { self == .white ? "White" : "Black" }
}

public extension MoveApplier {
  /// True if every move of `uci` can be played, in order, from `fen`.
  static func isLegalLine(_ uci: [String], from fen: String) -> Bool {
    guard var position = Position(fen: fen) else { return false }
    for lan in uci {
      guard let (_, next) = apply(lan, to: position) else { return false }
      position = next
    }
    return true
  }
}

/// Applies a UCI move ("e7e8q") to a position using ChessKit's legal-move rules.
public enum MoveApplier {
  public static func apply(_ uci: String, to position: Position) -> (move: Move, position: Position)? {
    guard uci.count >= 4 else { return nil }
    let chars = Array(uci)
    let from = Square(String(chars[0...1])), to = Square(String(chars[2...3]))
    // ChessKit's Board doesn't check whose turn it is, so we do: a move for the wrong side
    // means the line doesn't belong to this position (see docs/decisions/0008).
    guard position.piece(at: from)?.color == position.sideToMove else { return nil }
    var board = Board(position: position)
    guard var move = board.move(pieceAt: from, to: to) else { return nil }
    if case .promotion(let pending) = board.state {
      let kind: Piece.Kind = switch chars.count > 4 ? chars[4] : "q" {
        case "n": .knight
        case "b": .bishop
        case "r": .rook
        default: .queen
      }
      move = board.completePromotion(of: pending, to: kind)
    }
    return (move, board.position)
  }
}
