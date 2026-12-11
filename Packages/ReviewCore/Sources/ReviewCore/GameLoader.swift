import ChessKit
import Foundation

public enum GameLoaderError: LocalizedError, Equatable {
  case empty
  case unreadable(String)
  case noMoves

  public var errorDescription: String? {
    switch self {
    case .empty: "Paste a PGN first."
    case .unreadable(let detail): "Couldn't read that PGN (\(detail))."
    case .noMoves: "That PGN doesn't contain any moves."
    }
  }
}

/// Turns pasted PGN text into a flat list of plies with the position before/after each.
public enum GameLoader {

  public static func load(pgn raw: String) throws -> LoadedGame {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { throw GameLoaderError.empty }

    let cleaned = clean(trimmed)
    let game: Game
    do {
      game = try Game(pgn: cleaned)
    } catch {
      throw GameLoaderError.unreadable(String(describing: error))
    }

    guard let start = game.startingPosition else { throw GameLoaderError.noMoves }

    var plies: [Ply] = []
    var index = game.startingIndex
    var before = start
    while game.moves.hasIndex(after: index) {
      let next = game.moves.index(after: index)
      guard let move = game.moves[next], let after = game.positions[next] else { break }
      plies.append(Ply(
        index: plies.count,
        moveNumber: next.number,
        side: next.color,
        san: move.san,
        uci: move.lan,
        fenBefore: before.fen,
        fenAfter: after.fen
      ))
      before = after
      index = next
    }
    guard !plies.isEmpty else { throw GameLoaderError.noMoves }

    let tags = game.tags
    func tag(_ s: String) -> String? { s.isEmpty || s == "?" ? nil : s }
    let info = GameInfo(
      white: tag(tags.white) ?? "White",
      black: tag(tags.black) ?? "Black",
      whiteElo: tag(tags.other["WhiteElo"] ?? ""),
      blackElo: tag(tags.other["BlackElo"] ?? ""),
      result: tag(tags.result) ?? "*",
      date: tag(tags.date),
      event: tag(tags.event)
    )
    return LoadedGame(info: info, startFEN: start.fen, plies: plies, pgn: trimmed)
  }

  /// Strips things the PGN parser doesn't need and that sites add in different ways:
  /// `{comments}` (chess.com puts clock times there), `(variations)`, `;` comments and `$1` NAGs.
  static func clean(_ pgn: String) -> String {
    var out = ""
    var braceDepth = 0, parenDepth = 0
    var inTag = false, inLineComment = false
    for ch in pgn {
      if inLineComment {
        if ch == "\n" { inLineComment = false; out.append(ch) }
        continue
      }
      if braceDepth > 0 {
        if ch == "}" { braceDepth -= 1 }
        continue
      }
      if inTag {
        out.append(ch)
        if ch == "]" { inTag = false }
        continue
      }
      switch ch {
      case "[" where parenDepth == 0: inTag = true; out.append(ch)
      case "{": braceDepth += 1
      case "(": parenDepth += 1
      case ")": parenDepth = max(0, parenDepth - 1)
      case ";" where parenDepth == 0: inLineComment = true
      default: if parenDepth == 0 { out.append(ch) }
      }
    }
    // NAGs like $1, and "1... e5" style continuation numbers left behind once comments are removed.
    var s = out.replacingOccurrences(of: #"\$\d+"#, with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: #"\d+\.\.\."#, with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
    return s
  }
}
