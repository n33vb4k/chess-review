import ChessKit

/// Grades a move by how much of the mover's winning chances it gave away.
///
/// Thresholds live in one place so they're easy to tune after real-world use.
/// See docs/decisions/0004-move-classification.md for the reasoning.
public enum MoveClassifier {

  public struct Thresholds: Sendable {
    public var excellent = 2.0   // win% lost below this → Excellent
    public var good = 5.0
    public var inaccuracy = 10.0
    public var mistake = 20.0    // at or above this → Blunder
    public var onlyMoveGap = 10.0 // second-best must be this much worse for "Great"
    public var missedMateMax = 5  // missing a forced mate this short is always flagged
  }
  public static let thresholds = Thresholds()

  public struct Input: Sendable {
    public var ply: Ply
    public var before: PositionAnalysis
    public var evalAfter: Score
    public var previousPly: Ply?
    public var previousClassification: Classification?
  }

  public struct Output: Sendable {
    public var classification: Classification
    public var winBefore: Double
    public var winAfter: Double
    public var loss: Double
    public var accuracy: Double
  }

  public static func classify(_ input: Input) -> Output {
    let t = thresholds
    let side = input.ply.side
    let winBefore = Accuracy.winPercent(input.before.score, for: side)
    let winAfter = Accuracy.winPercent(input.evalAfter, for: side)
    let playedBest = input.before.bestMove == input.ply.uci

    // If you played the engine's move, any eval difference is search noise, not your fault.
    let loss = playedBest ? 0 : max(0, winBefore - winAfter)
    let accuracy = playedBest ? 100 : Accuracy.moveAccuracy(winBefore: winBefore, winAfter: winAfter)

    var c: Classification
    switch loss {
    case ..<t.excellent: c = playedBest ? .best : .excellent
    case ..<t.good: c = .good
    case ..<t.inaccuracy: c = .inaccuracy
    case ..<t.mistake: c = .mistake
    default: c = .blunder
    }

    // Miss: the opponent just erred and you didn't punish it, but you're not lost either.
    if [.mistake, .blunder].contains(c),
       let prev = input.previousClassification, [.mistake, .blunder, .miss].contains(prev),
       winAfter >= 40 {
      c = .miss
    }

    // Missed mate: win% hardly moves when you're already crushing (100% → 97%), so the
    // normal thresholds would call this "Good". But a short forced mate is exactly the
    // kind of thing you want pointed out, so it's always at least a Miss.
    if !playedBest, missedShortMate(input), ![.mistake, .blunder].contains(c) {
      c = .miss
    }

    if playedBest && isOnlyGoodMove(input, winBefore: winBefore) && !isRecapture(input) {
      c = .great
    }
    if loss < t.excellent && isSacrifice(input) && winAfter >= 50 && winBefore < 95 {
      c = .brilliant
    }
    return Output(classification: c, winBefore: winBefore, winAfter: winAfter, loss: loss, accuracy: accuracy)
  }

  /// You had a forced mate in ≤ `missedMateMax` and the move you played doesn't keep one.
  static func missedShortMate(_ input: Input) -> Bool {
    let side = input.ply.side
    guard let n = input.before.score.mateIn(for: side), n <= thresholds.missedMateMax else { return false }
    if case .gameOver(let winner) = input.evalAfter, winner == side { return false }  // you mated anyway
    return input.evalAfter.mateIn(for: side) == nil
  }

  /// "Great" = the best move was the *only* good move: the runner-up is much worse.
  static func isOnlyGoodMove(_ input: Input, winBefore: Double) -> Bool {
    guard input.before.lines.count >= 2 else { return false }
    let second = Accuracy.winPercent(input.before.lines[1].score, for: input.ply.side)
    return winBefore - second >= thresholds.onlyMoveGap && second < 90
  }

  /// Taking back on the square where the opponent just captured is usually obvious, not "great".
  static func isRecapture(_ input: Input) -> Bool {
    guard let prev = input.previousPly,
          let before = Position(fen: prev.fenBefore),
          BoardGeometry(before).piece(at: Square(String(prev.uci.dropFirst(2).prefix(2)))) != nil
    else { return false }
    return prev.uci.dropFirst(2).prefix(2) == input.ply.uci.dropFirst(2).prefix(2)
  }

  /// A sacrifice: you leave a minor piece or better where it can be taken for less.
  static func isSacrifice(_ input: Input) -> Bool {
    guard let after = BoardGeometry(fen: input.ply.fenAfter),
          let before = BoardGeometry(fen: input.ply.fenBefore) else { return false }
    let dest = Square(String(input.ply.uci.dropFirst(2).prefix(2)))
    guard let moved = after.piece(at: dest), BoardGeometry.value(moved.kind) >= 3 else { return false }
    // Capturing something at least as valuable isn't a sacrifice.
    if let captured = before.piece(at: dest), BoardGeometry.value(captured.kind) >= BoardGeometry.value(moved.kind) {
      return false
    }
    return after.isLoose(moved)
  }
}
