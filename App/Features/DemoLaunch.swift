import Foundation
import ReviewCore

/// Debug-only shortcuts for screenshots and quick manual testing, driven by
/// environment variables (e.g. from `xcrun simctl launch`):
///
///   CR_DEMO=1            analyse the built-in sample game on launch
///   CR_DEMO_PLY=8        jump straight into the review at that ply
///   CR_DEMO_EXPLORE=best open the "played" or "best" line on that move,
///                        "retry" to retry it, or "sandbox" to try a move (Nf3) yourself
///
/// Everything is gated on environment variables, which a normal tap-to-open launch never sets.
@MainActor
enum DemoLaunch {
  static let env = ProcessInfo.processInfo.environment

  static var game: LoadedGame? {
    guard env["CR_DEMO"] == "1" else { return nil }
    return try? GameLoader.load(pgn: samplePGN)
  }

  static func afterAnalysis(_ review: GameReview, path: inout [Route]) {
    guard let ply = env["CR_DEMO_PLY"].flatMap(Int.init) else { return }
    path.append(.review(review, startAt: ply))
  }

  static func onReviewAppear(_ model: ReviewViewModel) {
    switch env["CR_DEMO_EXPLORE"] {
    case "played": model.explore(.played)
    case "best": model.explore(.best)
    case "retry": model.startRetry()
    case "sandbox": model.startSandbox()
    default: break
    }
  }

  /// A short amateur-style game with clear mistakes on both sides.
  static let samplePGN = """
  [Event "Live Chess"]
  [Site "Chess.com"]
  [White "you"]
  [Black "opponent"]
  [Result "0-1"]
  [WhiteElo "800"]
  [BlackElo "815"]

  1. e4 {[%clk 0:09:58]} 1... e5 {[%clk 0:09:57]} 2. Nf3 {[%clk 0:09:55]} 2... Nc6 {[%clk 0:09:54]}
  3. Bc4 {[%clk 0:09:50]} 3... Nd4 {[%clk 0:09:45]} 4. Nxe5 {[%clk 0:09:40]} 4... Qg5 {[%clk 0:09:30]}
  5. Nxf7 {[%clk 0:09:20]} 5... Qxg2 {[%clk 0:09:15]} 6. Rf1 {[%clk 0:09:10]} 6... Qxe4+ {[%clk 0:09:05]}
  7. Be2 {[%clk 0:09:00]} 7... Nf3# {[%clk 0:08:58]} 0-1
  """
}
