import ChessKit
import Observation
import ReviewCore
import SwiftUI

/// Which engine line the user is stepping through.
enum LineKind {
  case played   // what happens after the move that was actually played
  case best     // what the engine wanted instead
}

/// A "Retry" of one of your mistakes: you get the position again and try to find better.
struct RetryState {
  enum Phase: Equatable {
    case waiting                                   // your turn: find a better move
    case checking(san: String)                     // asking the engine about your attempt
    case result(RetryJudge.Verdict, san: String)
  }
  var move: MoveReview
  var phase: Phase = .waiting
  /// Position shown while judging / after: your attempt played on the board.
  var attempt: Variation.Step?
  var tries = 0
}

/// What the engine thinks of the position you've reached in the sandbox.
struct LiveEval: Equatable {
  var fen: String
  var score: Score?
  var bestUCI: String?
  var bestLine: [String] = []      // SAN, for display
  var thinking = true
}

/// State for the review screen. Views read from it and call its methods;
/// all navigation rules live here rather than being spread across views.
///
/// The screen is in one of four modes, checked in this order:
///   1. retry    – you're re-trying one of your mistakes
///   2. sandbox  – you're moving pieces yourself, with live engine analysis
///   3. exploring – stepping through one of the review's engine lines
///   4. the game itself
@MainActor
@Observable
final class ReviewViewModel {
  let review: GameReview

  /// -1 = the starting position, 0 = after the first move, and so on.
  private(set) var currentIndex: Int = -1

  /// When non-nil, the board is showing an engine line instead of the game.
  private(set) var exploring: (kind: LineKind, line: Line, step: Int)?

  /// When non-nil, you're playing your own moves ("what if…?").
  private(set) var sandbox: Variation?
  private(set) var live: LiveEval?

  private(set) var retry: RetryState?

  /// Tap-to-move selection.
  private(set) var selected: Square?
  private(set) var targets: [Square] = []

  var flipped: Bool

  /// Your mistakes and standout moves, for "next key moment".
  let keyMoments: [Int]

  @ObservationIgnored private var liveTask: Task<Void, Never>?
  @ObservationIgnored private var retryTask: Task<Void, Never>?
  @ObservationIgnored var sounds: SoundPlayer? = .shared
  /// Live analysis is quicker than the review's own depth: it reruns on every move you try.
  @ObservationIgnored var liveDepth = 14

  init(review: GameReview, flipped: Bool, startAt: Int = -1) {
    self.review = review
    self.flipped = flipped
    self.currentIndex = min(max(startAt, -1), review.moves.count - 1)
    self.keyMoments = KeyMoments.indices(in: review)
  }

  var currentMove: MoveReview? {
    review.moves.indices.contains(currentIndex) ? review.moves[currentIndex] : nil
  }

  var voice: Voice { Voice(user: review.userSide) }

  // MARK: Navigation (◀ ▶ act on whatever mode you're in)

  var canGoBack: Bool {
    if retry != nil { return false }
    if let s = sandbox { return s.cursor > -1 }
    return exploring.map { $0.step > -1 } ?? (currentIndex > -1)
  }

  var canGoForward: Bool {
    if retry != nil { return false }
    if let s = sandbox { return s.cursor < s.steps.count - 1 }
    return exploring.map { $0.step < $0.line.steps.count - 1 } ?? (currentIndex < review.moves.count - 1)
  }

  func forward() {
    if sandbox != nil { return seekSandbox(by: 1) }
    if let e = exploring { return stepLine(to: e.step + 1) }
    go(to: currentIndex + 1)
  }

  func back() {
    if sandbox != nil { return seekSandbox(by: -1) }
    if let e = exploring { return stepLine(to: e.step - 1) }
    go(to: currentIndex - 1)
  }

  func first() {
    if sandbox != nil { return seekSandbox(to: -1) }
    exploring == nil ? go(to: -1) : stepLine(to: -1)
  }

  func last() {
    if let s = sandbox { return seekSandbox(to: s.steps.count - 1) }
    exploring.map { stepLine(to: $0.line.steps.count - 1) } ?? go(to: review.moves.count - 1)
  }

  func go(to index: Int) {
    leaveModes()
    let target = min(max(index, -1), review.moves.count - 1)
    let from = currentIndex
    currentIndex = target
    guard target != from else { return }
    if target > from, let move = currentMove {
      // Forward: the move's own sound, then a chime if it was notable.
      sounds?.play(SoundCue.forMove(san: move.ply.san))
      if let chime = SoundCue.forGrade(move.classification) { sounds?.play(chime, delay: .milliseconds(160)) }
    } else {
      sounds?.play(.move)
    }
  }

  // MARK: Key moments

  var nextKeyMoment: Int? { keyMoments.first { $0 > currentIndex } }
  var previousKeyMoment: Int? { keyMoments.last { $0 < currentIndex } }
  var keyMomentNumber: Int? { keyMoments.firstIndex(of: currentIndex).map { $0 + 1 } }

  // MARK: Engine lines

  func explore(_ kind: LineKind) {
    guard let move = currentMove else { return }
    let line = kind == .played ? move.explanation.playedLine : move.explanation.bestLine
    guard let line else { return }
    leaveModes()
    // Start one step in for the played line, since step 0 is the move we're already looking at.
    exploring = (kind, line, kind == .played ? 0 : -1)
  }

  func stopExploring() { leaveModes() }

  private func stepLine(to step: Int) {
    guard let e = exploring else { return }
    let new = min(max(step, -1), e.line.steps.count - 1)
    guard new != e.step else { return }
    exploring = (e.kind, e.line, new)
    clearSelection()
    if new > e.step, let s = currentLineStep { sounds?.play(SoundCue.forMove(san: s.san)) } else { sounds?.play(.move) }
  }

  var currentLineStep: LineStep? {
    guard let e = exploring, e.line.steps.indices.contains(e.step) else { return nil }
    return e.line.steps[e.step]
  }

  /// "What is this move for?" for a step of an engine line: the walkthrough's per-move coaching.
  func idea(for step: LineStep, in line: Line) -> String? {
    let before = step.index == 0 ? line.startFEN : line.steps[step.index - 1].fenAfter
    let previous = step.index == 0 ? nil : line.steps[step.index - 1].uci
    return MoveIdeas.describe(fen: before, uci: step.uci, previousUCI: previous, voice: voice)
  }

  /// The coach's one-line "what this move does" for the game move on screen.
  var coachIdea: String? {
    guard let move = currentMove else { return nil }
    let previous = currentIndex > 0 ? review.moves[currentIndex - 1].ply.uci : nil
    return MoveIdeas.describe(fen: move.ply.fenBefore, uci: move.ply.uci, previousUCI: previous, voice: voice)
  }

  // MARK: Moving pieces yourself

  /// The position you'd be moving from right now.
  var interactiveFEN: String {
    if let r = retry { return r.attempt?.fenAfter ?? r.move.ply.fenBefore }
    return boardState.fen
  }

  func tap(_ square: Square) {
    if let from = selected, targets.contains(square) {
      return move(from: from, to: square)
    }
    let v = Variation(startFEN: interactiveFEN)
    let options = v.targets(from: square)
    if options.isEmpty || selected == square {
      clearSelection()
    } else {
      selected = square
      targets = options
    }
  }

  /// Can a drag start on this square? (A piece of the side to move.)
  func canDrag(_ square: Square) -> Bool {
    if case .checking = retry?.phase { return false }
    return !Variation(startFEN: interactiveFEN).targets(from: square).isEmpty
  }

  func dragBegan(_ square: Square) {
    selected = square
    targets = Variation(startFEN: interactiveFEN).targets(from: square)
  }

  func move(from: Square, to: Square) {
    clearSelection()
    guard from != to else { return }
    if retry != nil { return attemptRetry(from: from, to: to) }

    // Moving a piece anywhere else branches off into the sandbox, from whatever is on screen.
    var v = sandbox ?? Variation(startFEN: boardState.fen)
    guard let step = v.play(from: from, to: to) else {
      sounds?.play(.illegal)
      return
    }
    if sandbox == nil {
      sandboxOrigin = sandboxOriginLabel
      exploring = nil
    }
    sandbox = v
    sounds?.play(SoundCue.forMove(san: step.san))
    analyseLive()
  }

  /// Where the sandbox branched from, e.g. "after 12... Qxg2" (for the header).
  private(set) var sandboxOrigin = ""

  private var sandboxOriginLabel: String {
    if let e = exploring {
      let step = e.line.steps.indices.contains(e.step) ? e.line.steps[e.step] : nil
      return step.map { "in the engine line, after \($0.san)" } ?? "from the line's start"
    }
    return currentMove.map { "after \($0.ply.numberLabel) \($0.ply.san)" } ?? "from the start"
  }

  /// Opens the sandbox on the current position without moving anything yet.
  func startSandbox() {
    let fen = boardState.fen
    sandboxOrigin = sandboxOriginLabel
    exploring = nil
    sandbox = Variation(startFEN: fen)
    analyseLive()
  }

  func playEngineMove() {
    guard let uci = live?.bestUCI, uci.count >= 4 else { return }
    let sq = BoardState.squares(ofUCI: uci)!
    move(from: sq.from, to: sq.to)
  }

  func seekSandbox(to index: Int) {
    guard var v = sandbox else { return }
    let old = v.cursor
    v.seek(index)
    guard v.cursor != old else { return }
    sandbox = v
    clearSelection()
    if v.cursor > old, let s = v.current { sounds?.play(SoundCue.forMove(san: s.san)) } else { sounds?.play(.move) }
    analyseLive()
  }

  private func seekSandbox(by delta: Int) {
    guard let v = sandbox else { return }
    seekSandbox(to: v.cursor + delta)
  }

  func stopSandbox() { leaveModes() }

  /// The coach's comment on the move you just played in the sandbox.
  var sandboxIdea: String? {
    guard let v = sandbox, let step = v.current else { return nil }
    let previous = step.index > 0 ? v.steps[step.index - 1].uci : nil
    return MoveIdeas.describe(fen: step.fenBefore, uci: step.uci, previousUCI: previous, voice: voice)
  }

  /// Ask Stockfish about the sandbox position. Only the newest request matters: moving
  /// again cancels the old one (the engine queues requests, see StockfishEvaluator).
  private func analyseLive() {
    liveTask?.cancel()
    guard let fen = sandbox?.fen else { return }
    if let over = BoardGeometry(fen: fen)?.gameOverResult() {
      live = LiveEval(fen: fen, score: over, thinking: false)
      return
    }
    live = LiveEval(fen: fen, score: live?.score, thinking: true)
    let depth = liveDepth
    liveTask = Task { [weak self] in
      guard let result = try? await StockfishEvaluator.shared.analyse(fen: fen, depth: depth, lines: 2),
            !Task.isCancelled else { return }
      self?.applyLive(result, fen: fen)
    }
  }

  private func applyLive(_ result: PositionAnalysis, fen: String) {
    guard sandbox?.fen == fen else { return }
    var sans: [String] = []
    if var p = Position(fen: fen) {
      for uci in result.lines.first?.pv.prefix(6) ?? [] {
        guard let (m, next) = MoveApplier.apply(uci, to: p) else { break }
        sans.append(m.san); p = next
      }
    }
    live = LiveEval(fen: fen, score: result.score, bestUCI: result.bestMove, bestLine: sans, thinking: false)
  }

  // MARK: Retry

  var canRetry: Bool {
    guard let move = currentMove, exploring == nil, sandbox == nil else { return false }
    return KeyMoments.retryable(move, userSide: review.userSide)
  }

  func startRetry() {
    guard let move = currentMove, canRetry else { return }
    leaveModes()
    retry = RetryState(move: move)
  }

  func retryAgain() {
    guard var r = retry else { return }
    r.phase = .waiting
    r.attempt = nil
    retry = r
  }

  func stopRetry() { leaveModes() }

  /// Gave up: show the engine's move as a line.
  func showRetryAnswer() {
    explore(.best)
  }

  private func attemptRetry(from: Square, to: Square) {
    guard var r = retry, r.phase == .waiting || isTryAgain(r.phase) else { return }
    var v = Variation(startFEN: r.move.ply.fenBefore)
    guard let step = v.play(from: from, to: to) else {
      sounds?.play(.illegal)
      return
    }
    sounds?.play(SoundCue.forMove(san: step.san))
    r.attempt = step
    r.tries += 1
    let before = PositionAnalysis(
      lines: [EngineLine(score: r.move.evalBefore, pv: r.move.bestMoveUCI.map { [$0] } ?? [])], depth: review.depth)
    let quick = RetryJudge.judge(before: before, gameUCI: r.move.ply.uci, attemptUCI: step.uci,
                                 evalAfterAttempt: nil, side: r.move.ply.side)
    if quick == .best || quick == .sameAsGame {
      r.phase = .result(quick, san: step.san)
      retry = r
      sounds?.play(quick == .best ? .good : .bad, delay: .milliseconds(180))
      return
    }
    // Anything else: ask the engine how much it gives away.
    r.phase = .checking(san: step.san)
    retry = r
    let depth = review.depth, fen = step.fenAfter, gameUCI = r.move.ply.uci, side = r.move.ply.side
    retryTask?.cancel()
    retryTask = Task { [weak self] in
      let eval = try? await StockfishEvaluator.shared.analyse(fen: fen, depth: depth, lines: 2)
      guard !Task.isCancelled, let self, var r = self.retry, r.attempt?.fenAfter == fen else { return }
      let verdict = RetryJudge.judge(before: before, gameUCI: gameUCI, attemptUCI: step.uci,
                                     evalAfterAttempt: eval?.score, side: side)
      r.phase = .result(verdict, san: step.san)
      self.retry = r
      if case .good = verdict { self.sounds?.play(.good) } else { self.sounds?.play(.bad) }
    }
  }

  private func isTryAgain(_ p: RetryState.Phase) -> Bool {
    if case .result(.tryAgain, _) = p { return true }
    if case .result(.sameAsGame, _) = p { return true }
    return false
  }

  // MARK: Mode housekeeping

  private func leaveModes() {
    exploring = nil
    sandbox = nil
    live = nil
    retry = nil
    liveTask?.cancel()
    retryTask?.cancel()
    clearSelection()
  }

  private func clearSelection() {
    selected = nil
    targets = []
  }

  // MARK: What the board shows

  var boardState: BoardState {
    var state = rawBoardState
    state.selected = selected
    state.targets = targets
    return state
  }

  private var rawBoardState: BoardState {
    if let r = retry {
      guard let attempt = r.attempt else { return BoardState(fen: r.move.ply.fenBefore, lastMove: nil, badge: nil) }
      var badge: Classification?
      if case .result(let verdict, _) = r.phase {
        badge = switch verdict {
        case .best: .best
        case .good: .excellent
        case .tryAgain: .mistake
        case .sameAsGame: r.move.classification
        }
      }
      return BoardState(fen: attempt.fenAfter, lastMove: BoardState.squares(ofUCI: attempt.uci), badge: badge)
    }

    if let v = sandbox {
      var arrows: [BoardArrow] = []
      if let live, live.fen == v.fen, !live.thinking, let best = BoardState.squares(ofUCI: live.bestUCI) {
        arrows.append(BoardArrow(from: best.from, to: best.to, color: Theme.bestArrow))
      }
      return BoardState(fen: v.fen, lastMove: BoardState.squares(ofUCI: v.current?.uci), badge: nil, arrows: arrows)
    }

    if let e = exploring {
      guard let step = currentLineStep else {
        return BoardState(fen: e.line.startFEN, lastMove: nil, badge: nil,
                          arrows: nextLineArrow(e.line.steps.first))
      }
      let next = e.line.steps.indices.contains(e.step + 1) ? e.line.steps[e.step + 1] : nil
      return BoardState(fen: step.fenAfter, lastMove: BoardState.squares(ofUCI: step.uci), badge: nil,
                        arrows: nextLineArrow(next))
    }

    guard let move = currentMove else {
      return BoardState(fen: review.game.startFEN, lastMove: nil, badge: nil)
    }
    var arrows: [BoardArrow] = []
    // For anything short of the best move, show what the best move was.
    if ![.best, .great, .brilliant].contains(move.classification),
       let best = BoardState.squares(ofUCI: move.bestMoveUCI) {
      arrows.append(BoardArrow(from: best.from, to: best.to, color: Theme.bestArrow))
    }
    return BoardState(fen: move.ply.fenAfter, lastMove: BoardState.squares(ofUCI: move.ply.uci),
                      badge: move.classification, arrows: arrows)
  }

  /// While exploring, an arrow previews the *next* move so you can see it coming.
  private func nextLineArrow(_ step: LineStep?) -> [BoardArrow] {
    guard let step, let sq = BoardState.squares(ofUCI: step.uci) else { return [] }
    let you = review.userSide ?? currentMove?.ply.side ?? .white
    return [BoardArrow(from: sq.from, to: sq.to, color: step.side == you ? Theme.bestArrow : Theme.threatArrow)]
  }

  /// Is the move on screen the opponent's? (Only known when the user's side is known.)
  var isOpponentMove: Bool {
    guard let user = review.userSide, let move = currentMove else { return false }
    return move.ply.side != user
  }

  /// Whose material the +/− chips count.
  var materialOwner: String {
    if review.userSide != nil { return "you" }
    return currentMove?.ply.side.name ?? "White"
  }

  /// The evaluation for the eval bar (White's point of view).
  var displayedScore: Score {
    if let live, sandbox != nil, let s = live.score { return s }
    if let r = retry { return r.move.evalBefore }
    return currentMove?.evalAfter ?? review.startEval
  }

  // MARK: Sharing

  var shareMoveText: String? {
    currentMove.map { ReviewExport.moveSummary($0, review: review) }
  }

  var shareSandboxText: String? {
    guard let v = sandbox, !v.steps.isEmpty else { return nil }
    var s = "What if? \(sandboxOrigin): \(v.movetext)"
    if let live, let score = live.score, live.fen == v.fen { s += " (engine: \(score.label))" }
    return s
  }
}
