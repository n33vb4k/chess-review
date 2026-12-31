import ChessKit
import ChessKitEngine
import Foundation
import ReviewCore

enum EngineError: LocalizedError {
  case missingNetwork(String)
  case failedToStart
  case timedOut

  var errorDescription: String? {
    switch self {
    case .missingNetwork(let name): "Stockfish's network file \(name) is missing. Run scripts/fetch-nnue.sh and rebuild."
    case .failedToStart: "Stockfish didn't start."
    case .timedOut: "Stockfish stopped responding."
    }
  }
}

/// Runs Stockfish on-device and answers "evaluate this position" requests.
///
/// The engine speaks UCI: we send text commands and it streams back text responses.
/// That's a message stream, not a function call, so this actor turns it into a normal
/// `async` function:
///
/// 1. One long-lived reader task consumes the engine's response stream forever.
/// 2. `analyse` sends `position` + `go`, then suspends on a continuation.
/// 3. The reader collects `info` lines and, on `bestmove`, resumes that continuation.
///
/// Being an `actor` means only one piece of code touches this state at a time, so the
/// reader and `analyse` can't race each other.
actor StockfishEvaluator: PositionEvaluator {
  static let shared = StockfishEvaluator()

  private var engine = StockfishEvaluator.makeEngine()
  private var readerTask: Task<Void, Never>?
  private var isReady = false

  /// Finished results, keyed by depth + position. If analysis is interrupted (e.g. the phone
  /// locks) a retry skips everything already done instead of starting from scratch.
  private var cache: [String: PositionAnalysis] = [:]

  private static func makeEngine() -> Engine {
    Engine(type: .stockfish, loggingEnabled: ProcessInfo.processInfo.environment["CR_ENGINE_LOG"] == "1")
  }

  // State for the one in-flight request.
  private var pending: CheckedContinuation<PositionAnalysis, Error>?
  private var requestID = 0
  private var sideToMove: Side = .white
  private var currentFEN = ""
  private var currentDepth = 0
  private var retried = false
  private var latest: [Int: (line: EngineLine, depth: Int)] = [:]

  // One search at a time. Actors are *re-entrant*: while `analyse` is suspended waiting
  // for Stockfish, a second caller can enter and would overwrite `pending`. That was
  // fine when only the full review used the engine; live analysis in the sandbox calls
  // it too, so callers now queue here.
  private var busy = false
  private var waiters: [CheckedContinuation<Void, Never>] = []

  func analyse(fen: String, depth: Int, lines: Int) async throws -> PositionAnalysis {
    let key = "\(depth)|\(fen)"
    if let cached = cache[key] { return cached }
    while busy { await withCheckedContinuation { waiters.append($0) } }
    busy = true
    defer {
      busy = false
      if !waiters.isEmpty { waiters.removeFirst().resume() }
    }
    // A caller that gave up while queued (e.g. you already moved on) doesn't search.
    try Task.checkCancellation()
    if let cached = cache[key] { return cached }
    let result = try await search(fen: fen, depth: depth)
    cache[key] = result
    return result
  }

  private func search(fen: String, depth: Int) async throws -> PositionAnalysis {
    try await startIfNeeded()

    requestID += 1
    let id = requestID
    latest = [:]
    sideToMove = Position(fen: fen)?.sideToMove ?? .white
    currentFEN = fen
    currentDepth = depth
    retried = false

    return try await withCheckedThrowingContinuation { continuation in
      pending = continuation
      Task {
        await engine.send(command: .position(.fen(fen)))
        await engine.send(command: .go(depth: depth))
      }
      // Safety net: if Stockfish dies, fail instead of spinning forever.
      Task { [weak self] in
        try? await Task.sleep(for: .seconds(45))
        await self?.timeOut(id)
      }
    }
  }

  // MARK: - Lifecycle

  private func startIfNeeded() async throws {
    guard !isReady else { return }

    // NNUE files ship inside the app bundle. Stockfish 17 needs both.
    let big = "nn-1111cefa1111", small = "nn-37f18f62d772"
    guard let bigURL = Bundle.main.url(forResource: big, withExtension: "nnue") else { throw EngineError.missingNetwork(big) }
    guard let smallURL = Bundle.main.url(forResource: small, withExtension: "nnue") else { throw EngineError.missingNetwork(small) }

    await engine.start(coreCount: ProcessInfo.processInfo.activeProcessorCount, multipv: 2)

    // Wait for the UCI handshake (uci → uciok → isready → readyok).
    for _ in 0..<200 where !(await engine.isRunning) {
      try await Task.sleep(for: .milliseconds(25))
    }
    guard await engine.isRunning, let stream = await engine.responseStream else { throw EngineError.failedToStart }

    readerTask = Task { [weak self] in
      for await response in stream {
        await self?.handle(response)
      }
    }

    await engine.send(command: .setoption(id: "EvalFile", value: bigURL.path))
    await engine.send(command: .setoption(id: "EvalFileSmall", value: smallURL.path))
    await engine.send(command: .setoption(id: "Hash", value: "64"))
    await engine.send(command: .ucinewgame)
    isReady = true
  }

  // MARK: - Responses

  private func handle(_ response: EngineResponse) {
    switch response {
    case .info(let info):
      guard let pv = info.pv, !pv.isEmpty, let raw = info.score, let depth = info.depth else { return }
      // Bound scores are mid-search guesses ("at least / at most"); skip them.
      if raw.lowerbound == true || raw.upperbound == true { return }
      guard let score = whitePOV(raw) else { return }
      let slot = info.multipv ?? 1
      // The engine wrapper delivers each output line through its own Task, so lines can
      // arrive out of order, even from the previous search. Only keep a line if it's at
      // least as deep as what we have AND legal from the position we actually asked about.
      if let existing = latest[slot], existing.depth > depth { return }
      guard MoveApplier.isLegalLine(pv, from: currentFEN) else { return }
      latest[slot] = (EngineLine(score: score, pv: pv), depth)

    case .bestmove:
      finish()

    default:
      break
    }
  }

  private func finish() {
    guard let continuation = pending else { return }
    // Nothing usable arrived (all lines filtered out): search once more rather than
    // returning an empty result that would be read as "equal position".
    if latest[1] == nil, !retried {
      retried = true
      let fen = currentFEN, depth = currentDepth
      Task {
        await engine.send(command: .position(.fen(fen)))
        await engine.send(command: .go(depth: depth))
      }
      return
    }
    pending = nil
    let lines = latest.keys.sorted().compactMap { latest[$0]?.line }
    let depth = latest[1]?.depth ?? 0
    continuation.resume(returning: PositionAnalysis(lines: lines, depth: depth))
  }

  private func timeOut(_ id: Int) {
    guard id == requestID, let continuation = pending else { return }
    pending = nil
    resetEngine()
    continuation.resume(throwing: EngineError.timedOut)
  }

  /// Throw the engine away and start clean next time. After iOS suspends the app (phone
  /// locked), the old engine can be half-alive; reusing it is what left analysis stuck at 0%.
  private func resetEngine() {
    readerTask?.cancel()
    readerTask = nil
    let old = engine
    Task { await old.stop() }
    engine = Self.makeEngine()
    isReady = false
  }

  /// UCI scores are from the side to move's point of view; we store White's.
  private func whitePOV(_ s: EngineResponse.Info.Score) -> Score? {
    let flip = sideToMove == .black ? -1 : 1
    if let mate = s.mate { return .mate(mate * flip) }
    if let cp = s.cp { return .cp(Int(cp) * flip) }
    return nil
  }
}
