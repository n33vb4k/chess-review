import ChessKit
import Observation
import ReviewCore
import SwiftUI

/// Which engine line the user is stepping through.
enum LineKind {
  case played   // what happens after the move that was actually played
  case best     // what the engine wanted instead
}

/// State for the review screen. Views read from it and call its methods;
/// all navigation rules live here rather than being spread across views.
@MainActor
@Observable
final class ReviewViewModel {
  let review: GameReview

  /// -1 = the starting position, 0 = after the first move, and so on.
  private(set) var currentIndex: Int = -1

  /// When non-nil, the board is showing an engine line instead of the game.
  private(set) var exploring: (kind: LineKind, line: Line, step: Int)?

  var flipped: Bool

  init(review: GameReview, flipped: Bool, startAt: Int = -1) {
    self.review = review
    self.flipped = flipped
    self.currentIndex = min(max(startAt, -1), review.moves.count - 1)
  }

  var currentMove: MoveReview? {
    review.moves.indices.contains(currentIndex) ? review.moves[currentIndex] : nil
  }

  // MARK: Game navigation

  var canGoBack: Bool { exploring.map { $0.step > -1 } ?? (currentIndex > -1) }
  var canGoForward: Bool { exploring.map { $0.step < $0.line.steps.count - 1 } ?? (currentIndex < review.moves.count - 1) }

  func forward() {
    if let e = exploring { return stepLine(to: e.step + 1) }
    go(to: currentIndex + 1)
  }

  func back() {
    if let e = exploring { return stepLine(to: e.step - 1) }
    go(to: currentIndex - 1)
  }

  func first() { exploring == nil ? go(to: -1) : stepLine(to: -1) }
  func last() { exploring.map { stepLine(to: $0.line.steps.count - 1) } ?? go(to: review.moves.count - 1) }

  func go(to index: Int) {
    exploring = nil
    currentIndex = min(max(index, -1), review.moves.count - 1)
  }

  // MARK: Line exploration

  func explore(_ kind: LineKind) {
    guard let move = currentMove else { return }
    let line = kind == .played ? move.explanation.playedLine : move.explanation.bestLine
    guard let line else { return }
    // Start one step in for the played line, since step 0 is the move we're already looking at.
    exploring = (kind, line, kind == .played ? 0 : -1)
  }

  func stopExploring() { exploring = nil }

  private func stepLine(to step: Int) {
    guard let e = exploring else { return }
    exploring = (e.kind, e.line, min(max(step, -1), e.line.steps.count - 1))
  }

  var currentLineStep: LineStep? {
    guard let e = exploring, e.line.steps.indices.contains(e.step) else { return nil }
    return e.line.steps[e.step]
  }

  // MARK: What the board shows

  var boardState: BoardState {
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
  var displayedScore: Score { currentMove?.evalAfter ?? review.startEval }
}
