import Foundation

/// Converts engine scores into "chance of winning" and move accuracy.
///
/// Why not just use centipawns? Because losing 200cp when you're already +900 barely
/// matters, while losing 200cp in a level position is huge. Win% captures that: the
/// curve is steep around 0 and flat at the extremes. The constants are the ones Lichess
/// publishes (fitted on millions of real games), see docs/decisions/0004.
public enum Accuracy {

  /// Win chance (0–100) for `side`.
  public static func winPercent(_ score: Score, for side: Side) -> Double {
    switch score {
    case .gameOver(let winner):
      guard let winner else { return 50 }
      return winner == side ? 100 : 0
    case .mate:
      return score.mateIn(for: side) != nil ? 100 : 0
    case .cp:
      let cp = Double(min(max(score.centipawns(for: side), -1000), 1000))
      return 50 + 50 * (2 / (1 + exp(-0.00368208 * cp)) - 1)
    }
  }

  /// Accuracy (0–100) of a single move given the mover's win% before and after.
  public static func moveAccuracy(winBefore: Double, winAfter: Double) -> Double {
    let loss = max(0, winBefore - winAfter)
    let acc = 103.1668 * exp(-0.04354 * loss) - 3.1669
    return min(100, max(0, acc))
  }

  /// Game accuracy: the average of the arithmetic and harmonic means.
  /// The harmonic mean punishes a few terrible moves more than a plain average would,
  /// which matches how a blunder actually decides a game.
  public static func gameAccuracy(_ values: [Double]) -> Double {
    guard !values.isEmpty else { return 0 }
    let mean = values.reduce(0, +) / Double(values.count)
    let harmonic = Double(values.count) / values.map { 1 / max($0, 1) }.reduce(0, +)
    return (mean + harmonic) / 2
  }
}
