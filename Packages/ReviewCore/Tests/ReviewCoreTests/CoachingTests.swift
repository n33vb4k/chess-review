import ChessKit
import Testing
@testable import ReviewCore

let start = Position.standard.fen

@Suite("Move ideas")
struct MoveIdeasTests {
  let you = Voice(user: .white)

  @Test func developingMoveSaysSo() {
    #expect(MoveIdeas.describe(fen: start, uci: "g1f3", voice: you) == "You develop the knight.")
  }

  @Test func centralPawnClaimsSpace() {
    #expect(MoveIdeas.describe(fen: start, uci: "e2e4", voice: you) == "You claim space in the centre.")
  }

  @Test func opponentIsNamedByColour() {
    let afterE4 = "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1"
    #expect(MoveIdeas.describe(fen: afterE4, uci: "b8c6", voice: you) == "Black develops the knight.")
  }

  @Test func castlingIsExplained() throws {
    let fen = "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1"
    let s = try #require(MoveIdeas.describe(fen: fen, uci: "e1g1", voice: you))
    #expect(s.hasPrefix("You castle, getting your king to safety"))
  }

  @Test func newAttackOnUndefendedPieceIsNamed() {
    // Knight to e5? No: knight to g5 attacks the undefended black knight on f7... use a clean one:
    // White rook moves to the d-file and hits the loose black knight on d6.
    let fen = "4k3/8/3n4/8/8/8/8/R3K3 w - - 0 1"
    #expect(MoveIdeas.describe(fen: fen, uci: "a1d1", voice: you) == "You attack the knight on d6.")
  }

  @Test func freeCaptureIsCalledFree() {
    let fen = "4k3/8/8/3n4/8/8/8/3RK3 w - - 0 1"
    #expect(MoveIdeas.describe(fen: fen, uci: "d1d5", voice: you) == "You win a free knight.")
  }

  @Test func recaptureIsTakingBack() {
    // Black just took on d4 (…Nxd4); White takes back with the queen.
    let fen = "4k3/8/8/8/3n4/8/8/3QK3 w - - 0 1"
    let s = MoveIdeas.describe(fen: fen, uci: "d1d4", previousUCI: "c6d4", voice: you)
    #expect(s == "You take back the knight.")
  }

  @Test func clauseThenThreatBecomesTwoSentences() {
    // Nxf7 from the demo game: grabs a pawn on a square the king covers, and forks Qg5/Rh8.
    let fen = "r1b1kbnr/pppp1ppp/8/4N1q1/2BnP3/8/PPPP1PPP/RNBQK2R w KQkq - 1 5"
    let s = MoveIdeas.describe(fen: fen, uci: "e5f7", voice: Voice(user: .white))
    #expect(s == "You grab the pawn, but the knight can be taken there. You also attack the queen on g5 and the rook on h8 at once.")
  }

  @Test func checkmateTrumpsEverything() {
    let fen = "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1"
    #expect(MoveIdeas.describe(fen: fen, uci: "a1a8", voice: you) == "You deliver checkmate.")
  }
}

@Suite("Sound cues")
struct SoundCueTests {
  @Test func mostImportantSoundWins() {
    #expect(SoundCue.forMove(san: "e4") == .move)
    #expect(SoundCue.forMove(san: "Nxe5") == .capture)
    #expect(SoundCue.forMove(san: "Nxe5+") == .check)
    #expect(SoundCue.forMove(san: "O-O-O") == .castle)
    #expect(SoundCue.forMove(san: "e8=Q") == .promote)
    #expect(SoundCue.forMove(san: "Qxf7#") == .gameEnd)
  }

  @Test func onlyStandoutGradesChime() {
    #expect(SoundCue.forGrade(.brilliant) == .good)
    #expect(SoundCue.forGrade(.blunder) == .bad)
    #expect(SoundCue.forGrade(.good) == nil)
    #expect(SoundCue.forGrade(.inaccuracy) == nil)
  }
}

@Suite("Variation sandbox")
struct VariationTests {
  @Test func playsLegalMovesAndRejectsIllegal() {
    var v = Variation(startFEN: start)
    #expect(v.play(from: Square("e2"), to: Square("e5")) == nil)
    #expect(v.play(from: Square("e7"), to: Square("e5")) == nil)   // not Black's turn
    #expect(v.play(from: Square("e2"), to: Square("e4"))?.san == "e4")
    #expect(v.play(from: Square("e7"), to: Square("e5"))?.san == "e5")
    #expect(v.movetext == "1. e4 e5")
  }

  @Test func targetsOnlyForSideToMove() {
    let v = Variation(startFEN: start)
    #expect(Set(v.targets(from: Square("g1"))) == [Square("f3"), Square("h3")])
    #expect(v.targets(from: Square("g8")).isEmpty)
  }

  @Test func playingAfterGoingBackReplacesTheRest() {
    var v = Variation(startFEN: start)
    v.play(uci: "e2e4"); v.play(uci: "e7e5"); v.play(uci: "g1f3")
    v.seek(0)
    v.play(uci: "c7c5")
    #expect(v.steps.map(\.san) == ["e4", "c5"])
    #expect(v.cursor == 1)
  }

  @Test func replayingTheNextMoveKeepsTheLine() {
    var v = Variation(startFEN: start)
    v.play(uci: "e2e4"); v.play(uci: "e7e5")
    v.seek(-1)
    v.play(uci: "e2e4")
    #expect(v.steps.count == 2)
    #expect(v.cursor == 0)
  }

  @Test func promotionDefaultsToQueen() {
    var v = Variation(startFEN: "8/4P3/8/8/8/8/k7/4K3 w - - 0 1")
    #expect(v.isPromotion(from: Square("e7"), to: Square("e8")))
    #expect(v.play(from: Square("e7"), to: Square("e8"))?.san.hasPrefix("e8=Q") == true)
  }

  @Test func blackStartNumbersCorrectly() {
    var v = Variation(startFEN: "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1")
    v.play(uci: "e7e5"); v.play(uci: "g1f3")
    #expect(v.movetext == "1... e5 2. Nf3")
  }
}

@Suite("Retry")
struct RetryTests {
  let analysis = PositionAnalysis(lines: [
    EngineLine(score: .cp(50), pv: ["g1f3"]),
    EngineLine(score: .cp(40), pv: ["b1c3"]),
  ], depth: 16)

  @Test func bestMoveIsBest() {
    #expect(RetryJudge.judge(before: analysis, gameUCI: "f2f3", attemptUCI: "g1f3", evalAfterAttempt: nil, side: .white) == .best)
  }

  @Test func repeatingTheGameMoveIsCalledOut() {
    #expect(RetryJudge.judge(before: analysis, gameUCI: "f2f3", attemptUCI: "f2f3", evalAfterAttempt: .cp(-200), side: .white) == .sameAsGame)
  }

  @Test func closeEnoughIsGood() {
    guard case .good = RetryJudge.judge(before: analysis, gameUCI: "f2f3", attemptUCI: "b1c3", evalAfterAttempt: .cp(40), side: .white)
    else { Issue.record("expected good"); return }
  }

  @Test func bigLossMeansTryAgain() {
    guard case .tryAgain = RetryJudge.judge(before: analysis, gameUCI: "f2f3", attemptUCI: "g2g4", evalAfterAttempt: .cp(-250), side: .white)
    else { Issue.record("expected try again"); return }
  }
}

@Suite("Export and key moments")
struct ExportTests {
  func review() async throws -> GameReview {
    let game = try GameLoader.load(pgn: chessComPGN)
    let nf6 = game.plies[5]
    let fake = FakeEvaluator(answers: [
      nf6.fenBefore: PositionAnalysis(lines: [EngineLine(score: .cp(40), pv: ["g7g6", "h5f3"])], depth: 18),
      nf6.fenAfter: PositionAnalysis(lines: [EngineLine(score: .mate(1), pv: ["h5f7"])], depth: 18),
    ])
    return try await ReviewRunner(evaluator: fake, depth: 18, userSide: .black).review(game)
  }

  @Test func pgnCarriesGradesAndBestMoves() async throws {
    let pgn = ReviewExport.annotatedPGN(try await review())
    #expect(pgn.contains("[White \"alice\"]"))
    #expect(pgn.contains("3. Bc4 Nf6?? { Blunder. Best was g6 (+0.4). } 4. Qxf7#"))
    #expect(pgn.hasSuffix("1-0"))
    // And it round-trips through our own loader.
    let reloaded = try GameLoader.load(pgn: pgn)
    #expect(reloaded.plies.map(\.san) == ["e4", "e5", "Qh5", "Nc6", "Bc4", "Nf6", "Qxf7#"])
  }

  @Test func keyMomentsIncludeYourBlunder() async throws {
    let r = try await review()
    #expect(KeyMoments.indices(in: r).contains(5))
    #expect(KeyMoments.retryable(r.moves[5], userSide: .black))
    #expect(!KeyMoments.retryable(r.moves[5], userSide: .white))
  }
}
