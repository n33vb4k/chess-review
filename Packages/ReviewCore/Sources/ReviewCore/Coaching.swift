import ChessKit
import Foundation

// MARK: - Retry

/// Judges a "Retry" attempt: you're shown a position where you went wrong and get another
/// go. The verdict uses the same win% scale as move grading, so "good enough" here means
/// the same thing as a Good move in the review.
public enum RetryJudge {
  public enum Verdict: Equatable, Sendable {
    /// The engine's top move.
    case best
    /// Not the top move, but you'd keep (almost) everything: graded Excellent or Good.
    case good(winLoss: Double)
    /// Still loses too much; the coach suggests trying again or showing the answer.
    case tryAgain(winLoss: Double)
    /// You played the same move as in the game.
    case sameAsGame
  }

  /// - Parameters:
  ///   - before: engine analysis of the position you're retrying.
  ///   - attemptUCI: the move you tried.
  ///   - evalAfterAttempt: engine eval after your attempt (White POV). Not needed if the
  ///     attempt is the best move or the game move.
  public static func judge(before: PositionAnalysis, gameUCI: String, attemptUCI: String,
                           evalAfterAttempt: Score?, side: Side) -> Verdict {
    if attemptUCI == before.bestMove { return .best }
    if attemptUCI == gameUCI { return .sameAsGame }
    guard let after = evalAfterAttempt else { return .tryAgain(winLoss: 100) }
    let loss = max(0, Accuracy.winPercent(before.score, for: side) - Accuracy.winPercent(after, for: side))
    return loss < MoveClassifier.thresholds.good ? .good(winLoss: loss) : .tryAgain(winLoss: loss)
  }
}

// MARK: - Key moments

/// The moves worth stopping on, in game order: the ones a coach would talk you through.
public enum KeyMoments {
  /// Errors and standout moves. If the user's side is known, only *their* errors count,
  /// plus the opponent's mistakes they could have punished (those matter to you too).
  public static func indices(in review: GameReview) -> [Int] {
    review.moves.filter { m in
      let notable = m.classification.isError && m.classification != .inaccuracy
        || [.brilliant, .great].contains(m.classification)
      guard notable else { return false }
      guard let user = review.userSide else { return true }
      return m.ply.side == user || [.mistake, .blunder].contains(m.classification)
    }.map(\.ply.index)
  }

  /// The user's own mistakes worth retrying (their side if known, otherwise both).
  public static func retryable(_ move: MoveReview, userSide: Side?) -> Bool {
    guard [.mistake, .miss, .blunder].contains(move.classification), move.bestMoveUCI != nil else { return false }
    return userSide.map { $0 == move.ply.side } ?? true
  }
}

// MARK: - Sharing

/// Turns a review into text you can send someone: an annotated PGN (opens in any chess
/// app with the grades and best moves as comments) or a one-line summary of a move.
public enum ReviewExport {

  /// PGN with each move's grade as a NAG (`?`, `??`, `!`…) and a comment naming the best
  /// move for errors, e.g. `14. Qxb7?? { Blunder. Best was Nd5 (+1.2). }`.
  public static func annotatedPGN(_ review: GameReview) -> String {
    let info = review.game.info
    var tags: [(String, String)] = [
      ("Event", info.event ?? "Game"), ("Date", info.date ?? "????.??.??"),
      ("White", info.white), ("Black", info.black), ("Result", info.result),
    ]
    if let e = info.whiteElo { tags.append(("WhiteElo", e)) }
    if let e = info.blackElo { tags.append(("BlackElo", e)) }
    if review.game.startFEN != Position.standard.fen {
      tags.append(("SetUp", "1")); tags.append(("FEN", review.game.startFEN))
    }
    tags.append(("Annotator", "Chess Review (Stockfish 17, depth \(review.depth))"))
    var out = tags.map { "[\($0.0) \"\($0.1.replacingOccurrences(of: "\"", with: "'"))\"]" }.joined(separator: "\n")
    out += "\n\n"

    var tokens: [String] = []
    for (i, m) in review.moves.enumerated() {
      if m.ply.side == .white || i == 0 { tokens.append(m.ply.numberLabel) }
      tokens.append(m.ply.san + nag(m.classification))
      if let c = comment(m) {
        tokens.append("{ \(c) }")
        // After a comment, Black's move needs its number again ("12... Nf6").
        if m.ply.side == .white, review.moves.indices.contains(i + 1) {
          tokens.append("\(m.ply.moveNumber)...")
        }
      }
    }
    tokens.append(info.result)
    return out + wrap(tokens)
  }

  /// "Move 14, Qxb7 (Black): Blunder. Best was Nd5 (+1.2)." for sharing one moment.
  public static func moveSummary(_ m: MoveReview, review: GameReview) -> String {
    let player = m.ply.side == .white ? review.game.info.white : review.game.info.black
    var s = "\(m.ply.numberLabel) \(m.ply.san) by \(player) — \(m.classification.title)."
    if let c = bestComment(m) { s += " " + c }
    if let line = m.explanation.bestLine, m.classification.isError {
      s += " Line: " + line.steps.prefix(6).map(\.san).joined(separator: " ")
    }
    return s
  }

  static func nag(_ c: Classification) -> String {
    switch c {
    case .brilliant: "!!"
    case .great: "!"
    case .inaccuracy: "?!"
    case .mistake, .miss: "?"
    case .blunder: "??"
    default: ""
    }
  }

  static func comment(_ m: MoveReview) -> String? {
    guard m.classification.isError || [.brilliant, .great].contains(m.classification) else { return nil }
    var s = "\(m.classification.title)."
    if let b = bestComment(m) { s += " " + b }
    return s
  }

  static func bestComment(_ m: MoveReview) -> String? {
    guard m.classification.isError, let best = m.bestMoveSAN else { return nil }
    return "Best was \(best) (\(m.evalBefore.label))."
  }

  /// PGN lines should stay under 80 characters.
  static func wrap(_ tokens: [String]) -> String {
    var lines: [String] = [], line = ""
    for t in tokens {
      if !line.isEmpty, line.count + 1 + t.count > 79 { lines.append(line); line = "" }
      line += (line.isEmpty ? "" : " ") + t
    }
    if !line.isEmpty { lines.append(line) }
    return lines.joined(separator: "\n")
  }
}
