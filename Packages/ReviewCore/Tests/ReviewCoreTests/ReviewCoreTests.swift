import ChessKit
import Testing
@testable import ReviewCore

// A PGN in the shape chess.com exports: tags, clock comments, "1..." continuations.
let chessComPGN = """
[Event "Live Chess"]
[Site "Chess.com"]
[White "alice"]
[Black "bob"]
[Result "1-0"]
[WhiteElo "812"]
[BlackElo "790"]

1. e4 {[%clk 0:09:58.1]} 1... e5 {[%clk 0:09:57.0]} 2. Qh5 {[%clk 0:09:50.2]} 2... Nc6
{[%clk 0:09:52.3]} 3. Bc4 {[%clk 0:09:45.0]} 3... Nf6 {[%clk 0:09:40.9]} 4. Qxf7# {[%clk 0:09:41.0]} 1-0
"""

@Suite("Loading PGN")
struct LoadingTests {
  @Test func parsesChessComExport() throws {
    let game = try GameLoader.load(pgn: chessComPGN)
    #expect(game.plies.map(\.san) == ["e4", "e5", "Qh5", "Nc6", "Bc4", "Nf6", "Qxf7#"])
    #expect(game.plies.map(\.uci) == ["e2e4", "e7e5", "d1h5", "b8c6", "f1c4", "g8f6", "h5f7"])
    #expect(game.info.white == "alice")
    #expect(game.info.whiteElo == "812")
    #expect(game.plies[5].numberLabel == "3...")
  }

  @Test func castlingAndPromotionUseEngineNotation() throws {
    let game = try GameLoader.load(pgn: "1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O")
    #expect(game.plies.last?.uci == "e1g1")
    let promo = try GameLoader.load(pgn: """
      [SetUp "1"]
      [FEN "8/P6k/8/8/8/8/8/K7 w - - 0 1"]

      1. a8=Q
      """)
    #expect(promo.plies.first?.uci == "a7a8q")
  }

  @Test func rejectsEmptyInput() {
    #expect(throws: GameLoaderError.empty) { try GameLoader.load(pgn: "   ") }
  }

  @Test func strippingKeepsTagsAndDropsVariations() {
    let cleaned = GameLoader.clean("[White \"a\"]\n1. e4 (1. d4 d5) e5 $1 {note} 2. Nf3")
    #expect(cleaned.contains("[White \"a\"]"))
    #expect(!cleaned.contains("d4"))
    #expect(!cleaned.contains("$1"))
  }
}

@Suite("Win% and accuracy")
struct AccuracyTests {
  @Test func levelPositionIsFiftyFifty() {
    #expect(Accuracy.winPercent(.cp(0), for: .white) == 50)
  }

  @Test func perspectiveFlips() {
    let w = Accuracy.winPercent(.cp(300), for: .white)
    let b = Accuracy.winPercent(.cp(300), for: .black)
    #expect(abs(w + b - 100) < 0.0001)
    #expect(w > 75)
  }

  @Test func matesAreCertain() {
    #expect(Accuracy.winPercent(.mate(3), for: .white) == 100)
    #expect(Accuracy.winPercent(.mate(3), for: .black) == 0)
    #expect(Accuracy.winPercent(.gameOver(winner: .black), for: .black) == 100)
  }

  @Test func perfectMoveIsHundredPercent() {
    #expect(Accuracy.moveAccuracy(winBefore: 60, winAfter: 60) > 99.9)
    #expect(Accuracy.moveAccuracy(winBefore: 60, winAfter: 20) < 20)
  }
}

@Suite("Board geometry")
struct GeometryTests {
  @Test func detectsCheckmate() throws {
    let game = try GameLoader.load(pgn: chessComPGN)
    let geo = try #require(BoardGeometry(fen: game.plies.last!.fenAfter))
    #expect(geo.gameOverResult() == .gameOver(winner: .white))
  }

  @Test func undefendedAttackedPieceIsLoose() throws {
    // White knight on g5 attacked by the h6 pawn.
    let geo = try #require(BoardGeometry(fen: "4k3/8/7p/6N1/8/8/8/4K3 b - - 0 1"))
    #expect(geo.isLoose(geo.piece(at: .g5)!))
  }

  @Test func defendedPieceAttackedByEqualIsNotLoose() throws {
    // White knight d4 defended by the e3 pawn, attacked only by a black knight.
    let geo = try #require(BoardGeometry(fen: "4k3/8/8/8/3N4/4P3/2n5/4K3 b - - 0 1"))
    #expect(!geo.isLoose(geo.piece(at: .d4)!))
  }
}

@Suite("Line narration")
struct NarrationTests {
  @Test func explainsAFork() throws {
    // White knight jumps to f7, hitting the queen on d8 and rook on h8.
    let fen = "r2qk2r/ppp2ppp/8/4N3/8/8/PPP2PPP/R2QK2R w KQkq - 0 1"
    let line = try #require(LineNarrator.narrate(fen: fen, uci: ["e5f7", "e8g8", "f7d8"], you: .black))
    #expect(line.steps[0].narration.contains("attacks their queen and their rook") == false)
    #expect(line.steps[0].narration.contains("your queen"))
    #expect(line.steps[0].narration.contains("your rook"))
    #expect(line.summary.contains("you lose a queen and a pawn"))
    #expect(line.steps.last?.materialSwing == -10)  // Nxf7 also grabs the f7 pawn
    #expect(line.steps.last?.isKeyMoment == true)
  }

  @Test func trimsLineOnceMaterialSettles() throws {
    let start = Position.standard.fen
    // 1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Bxc6 dxc6 5. O-O f6 6. d4
    let uci = ["e2e4", "e7e5", "g1f3", "b8c6", "f1b5", "a7a6", "b5c6", "d7c6", "e1g1", "f7f6", "d2d4"]
    let line = try #require(LineNarrator.narrate(fen: start, uci: uci, you: .white, maxPlies: 11))
    #expect(line.steps.count == 8)  // stops right after the recapture dxc6
    #expect(line.summary == "Pieces get traded, but material stays level.")
  }
}

// MARK: - End to end with a fake engine

/// A fake engine: returns canned analysis per FEN. This is the payoff of the
/// `PositionEvaluator` protocol: we can test the whole review without Stockfish.
struct FakeEvaluator: PositionEvaluator {
  var answers: [String: PositionAnalysis]
  func analyse(fen: String, depth: Int, lines: Int) async throws -> PositionAnalysis {
    answers[fen] ?? PositionAnalysis(lines: [EngineLine(score: .cp(30), pv: [])], depth: depth)
  }
}

@Suite("Full review")
struct ReviewTests {
  @Test func scholarsMateBlunderIsExplained() async throws {
    let game = try GameLoader.load(pgn: chessComPGN)
    let nf6 = game.plies[5]
    let fake = FakeEvaluator(answers: [
      // Before 3...Nf6: Black should defend with g6 or Qe7; roughly equal.
      nf6.fenBefore: PositionAnalysis(lines: [
        EngineLine(score: .cp(40), pv: ["g7g6", "h5f3", "g8f6"]),
        EngineLine(score: .cp(60), pv: ["d8e7"]),
      ], depth: 18),
      // After 3...Nf6: White mates in one.
      nf6.fenAfter: PositionAnalysis(lines: [EngineLine(score: .mate(1), pv: ["h5f7"])], depth: 18),
    ])

    let review = try await ReviewRunner(evaluator: fake, depth: 18, userSide: .black).review(game)
    let move = review.moves[5]
    #expect(move.classification == .blunder)
    #expect(move.bestMoveSAN == "g6")
    #expect(move.explanation.headline == "Nf6 is a blunder")
    #expect(move.explanation.reasons.first == "This allows checkmate in one.")
    #expect(move.explanation.playedLine?.summary == "This line ends with you getting checkmated.")
    #expect(move.explanation.bestLine?.steps.first?.san == "g6")
    // The final mating move is graded best, and needed no engine call (game over).
    #expect(review.moves[6].classification == .best || review.moves[6].classification == .great)
    #expect(review.accuracy(for: .black) < review.accuracy(for: .white))
  }

  @Test func hangingPieceIsNamed() throws {
    // White plays Ng5?? and the h6 pawn takes it.
    let before = "4k3/8/7p/8/8/5N2/8/4K3 w - - 0 1"
    let after = "4k3/8/7p/6N1/8/8/8/4K3 b - - 1 1"
    let ply = Ply(index: 0, moveNumber: 1, side: .white, san: "Ng5", uci: "f3g5", fenBefore: before, fenAfter: after)
    let ex = Explainer.explain(.init(
      ply: ply, classification: .blunder,
      before: PositionAnalysis(lines: [EngineLine(score: .cp(250), pv: ["f3d4"])], depth: 18),
      after: PositionAnalysis(lines: [EngineLine(score: .cp(-90), pv: ["h6g5"])], depth: 18),
      evalAfter: .cp(-90), userSide: .white))
    #expect(ex.reasons.contains("You moved your knight to g5, where it can be taken for free."))
    #expect(ex.reasons.contains { $0.contains("you lose a knight") })
  }
}

@Suite("Key moment")
struct KeyMomentTests {
  @Test func keyMomentIsTheLossNotTheRecapture() throws {
    // Black (you) plays ...Nd4?; White takes e5 with the knight later. The key moment must
    // be a move where Black loses material, never Black's own recapture.
    let fen = "r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 3"
    let line = try #require(LineNarrator.narrate(
      fen: fen, uci: ["c6d4", "f3d4", "e5d4", "c4f7"], you: .black))
    #expect(line.steps.last?.materialSwing == -1)
    let keys = line.steps.filter { $0.isKeyMoment }
    let key = try #require(keys.first)
    #expect(key.side == .white)
  }
}

@Suite("Missed mates")
struct MissedMateTests {
  // White has Ra8# (back-rank mate) but plays Ra7 instead. Still totally winning.
  let before = "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1"
  let after = "6k1/R4ppp/8/8/8/8/8/6K1 b - - 1 1"

  func review(evalAfter: Score) -> (MoveClassifier.Output, Explanation) {
    let ply = Ply(index: 0, moveNumber: 1, side: .white, san: "Ra7", uci: "a1a7", fenBefore: before, fenAfter: after)
    let beforeAnalysis = PositionAnalysis(lines: [EngineLine(score: .mate(1), pv: ["a1a8"])], depth: 18)
    let afterAnalysis = PositionAnalysis(lines: [EngineLine(score: evalAfter, pv: ["g8f8"])], depth: 18)
    let out = MoveClassifier.classify(.init(ply: ply, before: beforeAnalysis, evalAfter: evalAfter,
                                            previousPly: nil, previousClassification: nil))
    let ex = Explainer.explain(.init(ply: ply, classification: out.classification,
                                     before: beforeAnalysis, after: afterAnalysis, evalAfter: evalAfter, userSide: .white))
    return (out, ex)
  }

  @Test func missingMateWhileStillWinningIsAMiss() {
    let (out, ex) = review(evalAfter: .cp(1200))
    #expect(out.loss < 5)                       // win% barely moved…
    #expect(out.classification == .miss)        // …but it's still flagged
    #expect(ex.headline == "Ra7 misses a chance")
    #expect(ex.reasons.contains("You had checkmate in one here and missed it."))
    #expect(ex.reasons.contains("Better was Ra8#. It's checkmate."))
    #expect(ex.bestLine?.summary == "This line ends in checkmate for you.")
  }

  @Test func slowerMateIsNotAMiss() {
    let (out, _) = review(evalAfter: .mate(3))
    #expect(out.classification != .miss)
  }
}

@Suite("Perspective")
struct PerspectiveTests {
  // Same hanging-knight blunder by White, but the app's user played Black.
  let ply = Ply(index: 0, moveNumber: 1, side: .white, san: "Ng5", uci: "f3g5",
                fenBefore: "4k3/8/7p/8/8/5N2/8/4K3 w - - 0 1", fenAfter: "4k3/8/7p/6N1/8/8/8/4K3 b - - 1 1")

  func explain(user: Side?) -> Explanation {
    Explainer.explain(.init(
      ply: ply, classification: .blunder,
      before: PositionAnalysis(lines: [EngineLine(score: .cp(250), pv: ["f3d4"])], depth: 18),
      after: PositionAnalysis(lines: [EngineLine(score: .cp(-90), pv: ["h6g5"])], depth: 18),
      evalAfter: .cp(-90), userSide: user))
  }

  @Test func opponentsMistakeIsToldFromYourSide() throws {
    let ex = explain(user: .black)
    #expect(ex.reasons.contains("White moved their knight to g5, where it can be taken for free."))
    let line = try #require(ex.playedLine)
    #expect(line.steps[1].narration == "You play hxg5, taking White's knight.")
    #expect(line.steps.last?.materialSwing == 3)       // +3 is good for *you* (Black)
    #expect(line.summary.contains("you win a knight"))
  }

  @Test func unknownUserNamesBothSidesByColour() throws {
    let line = try #require(explain(user: nil).playedLine)
    #expect(line.steps[1].narration == "Black plays hxg5, taking White's knight.")
    #expect(line.summary.contains("White loses a knight"))
  }

  @Test func wrongSideMoveIsRejected() {
    // A black move can't be applied when it's White's turn: that's how stale engine
    // output from a different position gets caught.
    #expect(MoveApplier.isLegalLine(["h6h5"], from: ply.fenBefore) == false)
    #expect(MoveApplier.isLegalLine(["f3g5", "h6g5"], from: ply.fenBefore))
  }
}
