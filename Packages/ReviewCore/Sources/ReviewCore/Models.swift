import ChessKit
import Foundation

public typealias Side = Piece.Color

// MARK: - Engine output

/// An engine evaluation, always stored from **White's** point of view.
///
/// UCI engines report scores from the side-to-move's point of view, which makes
/// comparisons across moves error-prone. We normalise to White once, at the engine
/// boundary, and anything that needs "how good is this for Black?" asks explicitly via
/// `Accuracy.winPercent(score, for: .black)`.
public enum Score: Codable, Hashable, Sendable {
  /// Centipawns: 100 = roughly one pawn's advantage. Positive = good for White.
  case cp(Int)
  /// Forced mate in N moves (positive = White mates, negative = Black mates).
  case mate(Int)
  /// The game is already over on the board (checkmate, or `nil` winner for stalemate).
  case gameOver(winner: Side?)

  /// Short label for the eval bar, e.g. "+1.3" or "M4".
  public var label: String {
    switch self {
    case .cp(let v):
      let pawns = Double(abs(v)) / 100
      return (v >= 0 ? "+" : "-") + String(format: pawns >= 10 ? "%.0f" : "%.1f", pawns)
    case .mate(let m):
      return "M\(abs(m))"
    case .gameOver(let winner):
      switch winner {
      case .white: return "1-0"
      case .black: return "0-1"
      case nil: return "½-½"
      }
    }
  }

  /// The same score expressed for `side`, as a signed number of centipawns
  /// (mates become ±10 000). Handy for "did this side gain or lose?" comparisons.
  public func centipawns(for side: Side) -> Int {
    let white: Int
    switch self {
    case .cp(let v): white = v
    case .mate(let m): white = m > 0 ? 10_000 - m : -10_000 - m
    case .gameOver(let w): white = w == .white ? 10_000 : (w == .black ? -10_000 : 0)
    }
    return side == .white ? white : -white
  }

  /// Number of moves until `side` delivers mate, if they have a forced mate.
  public func mateIn(for side: Side) -> Int? {
    guard case .mate(let m) = self else { return nil }
    if side == .white, m > 0 { return m }
    if side == .black, m < 0 { return -m }
    return nil
  }
}

/// One line of engine analysis (with MultiPV the engine reports several).
public struct EngineLine: Codable, Hashable, Sendable {
  public var score: Score          // White's point of view
  public var pv: [String]          // "principal variation": the expected moves, in UCI (e.g. "e2e4")

  public init(score: Score, pv: [String]) {
    self.score = score
    self.pv = pv
  }
}

/// Everything the engine told us about one position.
public struct PositionAnalysis: Codable, Hashable, Sendable {
  /// Best line first. Can be empty for checkmate / stalemate positions.
  public var lines: [EngineLine]
  public var depth: Int

  public init(lines: [EngineLine], depth: Int) {
    self.lines = lines
    self.depth = depth
  }

  public var score: Score { lines.first?.score ?? .cp(0) }
  public var bestMove: String? { lines.first?.pv.first }
}

// MARK: - The game

/// A single half-move ("ply") of the game being reviewed.
public struct Ply: Codable, Hashable, Sendable, Identifiable {
  public var index: Int            // 0-based ply number
  public var moveNumber: Int       // 1. e4 e5 -> both have moveNumber 1
  public var side: Side            // who played it
  public var san: String           // "Nf3"
  public var uci: String           // "g1f3"
  public var fenBefore: String
  public var fenAfter: String

  public var id: Int { index }

  /// "12." for White, "12..." for Black.
  public var numberLabel: String { side == .white ? "\(moveNumber)." : "\(moveNumber)..." }
}

public struct GameInfo: Codable, Hashable, Sendable {
  public var white: String
  public var black: String
  public var whiteElo: String?
  public var blackElo: String?
  public var result: String
  public var date: String?
  public var event: String?
}

public struct LoadedGame: Codable, Hashable, Sendable {
  public var info: GameInfo
  public var startFEN: String
  public var plies: [Ply]
  /// The original PGN, kept so a review can always be re-run.
  public var pgn: String
}

// MARK: - The review

/// Move grades, best to worst. Named after common chess-annotation categories.
public enum Classification: String, Codable, CaseIterable, Sendable {
  case brilliant, great, best, excellent, good, inaccuracy, mistake, miss, blunder

  public var title: String { rawValue.capitalized }

  /// Annotation symbol shown on the board badge.
  public var symbol: String {
    switch self {
    case .brilliant: "!!"
    case .great: "!"
    case .best: "★"
    case .excellent: "👍"
    case .good: "✓"
    case .inaccuracy: "?!"
    case .mistake: "?"
    case .miss: "✕"
    case .blunder: "??"
    }
  }

  public var isError: Bool { [.inaccuracy, .mistake, .miss, .blunder].contains(self) }
}

/// One step of a line ("what happens next"), annotated so a learner can follow it.
public struct LineStep: Codable, Hashable, Sendable, Identifiable {
  public var index: Int
  public var san: String
  public var uci: String
  public var side: Side
  public var fenAfter: String
  /// Plain-English description of this step, e.g. "Black takes your knight on e5".
  public var narration: String
  /// Material balance after this step, from the perspective of the player being reviewed
  /// (in pawns; +3 means they are a knight up compared to before the line started).
  public var materialSwing: Int
  /// Is this the step where the main point of the line happens?
  public var isKeyMoment: Bool
  public var id: Int { index }
}

public struct Line: Codable, Hashable, Sendable {
  public var startFEN: String
  public var steps: [LineStep]
  /// Short summary of the net result, e.g. "You lose a knight and a pawn (−4)".
  public var summary: String
}

public struct Explanation: Codable, Hashable, Sendable {
  public var headline: String
  /// Bullet-point reasons, most important first.
  public var reasons: [String]
  /// What happens after the move that was actually played.
  public var playedLine: Line?
  /// What the engine wanted instead (nil when the played move *was* the best move).
  public var bestLine: Line?
}

public struct MoveReview: Codable, Hashable, Sendable, Identifiable {
  public var ply: Ply
  public var classification: Classification
  public var evalBefore: Score     // White POV, before the move (= eval of best play)
  public var evalAfter: Score      // White POV, after the move
  public var winPercentLoss: Double
  public var accuracy: Double
  public var bestMoveUCI: String?
  public var bestMoveSAN: String?
  public var explanation: Explanation
  public var id: Int { ply.index }
}

public struct GameReview: Codable, Hashable, Sendable {
  public var game: LoadedGame
  public var moves: [MoveReview]
  public var startEval: Score
  public var depth: Int
  /// Which side the app's user played (nil if unknown). Optional so reviews saved before
  /// this field existed still decode.
  public var userSide: Side? = nil

  public func accuracy(for side: Side) -> Double {
    Accuracy.gameAccuracy(moves.filter { $0.ply.side == side }.map(\.accuracy))
  }

  public func count(_ c: Classification, for side: Side) -> Int {
    moves.filter { $0.ply.side == side && $0.classification == c }.count
  }
}
