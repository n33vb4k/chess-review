import ChessKit
import Foundation

/// Anything that can evaluate a chess position. The app plugs Stockfish in here;
/// tests plug in a fake. This seam is what lets ReviewCore stay engine-free.
public protocol PositionEvaluator: Sendable {
  func analyse(fen: String, depth: Int, lines: Int) async throws -> PositionAnalysis
}

/// Runs a full game review: analyse every position, then classify and explain each move.
public struct ReviewRunner: Sendable {
  public var evaluator: any PositionEvaluator
  public var depth: Int
  public var userSide: Side?

  public init(evaluator: any PositionEvaluator, depth: Int, userSide: Side? = nil) {
    self.evaluator = evaluator
    self.depth = depth
    self.userSide = userSide
  }

  /// - Parameter progress: called with values 0...1 as positions are analysed.
  public func review(_ game: LoadedGame, progress: @Sendable (Double) async -> Void = { _ in }) async throws -> GameReview {
    let fens = [game.startFEN] + game.plies.map(\.fenAfter)
    var analyses: [PositionAnalysis] = []
    for (i, fen) in fens.enumerated() {
      try Task.checkCancellation()
      analyses.append(try await analyse(fen))
      await progress(Double(i + 1) / Double(fens.count))
    }
    return ReviewBuilder.build(game: game, analyses: analyses, depth: depth, userSide: userSide)
  }

  /// Positions that are already over (mate/stalemate) don't need the engine.
  private func analyse(_ fen: String) async throws -> PositionAnalysis {
    if let over = BoardGeometry(fen: fen)?.gameOverResult() {
      return PositionAnalysis(lines: [EngineLine(score: over, pv: [])], depth: 0)
    }
    // Two lines (MultiPV 2) so we can tell when the best move was the *only* good move.
    return try await evaluator.analyse(fen: fen, depth: depth, lines: 2)
  }
}

/// Pure function from (game, engine output) to a review. No async, no engine: easy to test.
public enum ReviewBuilder {
  public static func build(game: LoadedGame, analyses: [PositionAnalysis], depth: Int, userSide: Side? = nil) -> GameReview {
    precondition(analyses.count == game.plies.count + 1, "need one analysis per position")
    var reviews: [MoveReview] = []

    for (i, ply) in game.plies.enumerated() {
      let before = analyses[i], after = analyses[i + 1]
      let previous = i > 0 ? reviews[i - 1] : nil

      let graded = MoveClassifier.classify(.init(
        ply: ply, before: before, evalAfter: after.score,
        previousPly: previous?.ply, previousClassification: previous?.classification))

      let explanation = Explainer.explain(.init(
        ply: ply, classification: graded.classification,
        before: before, after: after, evalAfter: after.score, userSide: userSide))

      let bestUCI = before.bestMove
      reviews.append(MoveReview(
        ply: ply,
        classification: graded.classification,
        evalBefore: before.score,
        evalAfter: after.score,
        winPercentLoss: graded.loss,
        accuracy: graded.accuracy,
        bestMoveUCI: bestUCI,
        bestMoveSAN: bestUCI.flatMap { san(of: $0, fen: ply.fenBefore) },
        explanation: explanation
      ))
    }
    return GameReview(game: game, moves: reviews, startEval: analyses[0].score, depth: depth, userSide: userSide)
  }

  static func san(of uci: String, fen: String) -> String? {
    guard let pos = Position(fen: fen) else { return nil }
    return MoveApplier.apply(uci, to: pos)?.move.san
  }
}
