/// Which sound a moment on the board should make.
///
/// Deciding *which* sound is chess knowledge (a capture that gives check is a check, a
/// mate ends the game), so it lives here and is tested. *Playing* the sound is the app's
/// job (see App/Audio/SoundPlayer.swift). Same split as engine vs. PositionEvaluator.
public enum SoundCue: String, CaseIterable, Sendable {
  case move, capture, castle, check, promote, gameEnd
  /// Review feedback: a really good move (brilliant / great) or a correct retry.
  case good
  /// Review feedback: a mistake, miss or blunder, or a wrong retry.
  case bad
  /// Tried to make a move that isn't legal.
  case illegal

  /// The sound for a move, read from its SAN. Most important wins: mate > check >
  /// promotion > castling > capture.
  public static func forMove(san: String) -> SoundCue {
    if san.contains("#") { return .gameEnd }
    if san.contains("+") { return .check }
    if san.contains("=") { return .promote }
    if san.hasPrefix("O-O") { return .castle }
    if san.contains("x") { return .capture }
    return .move
  }

  /// A follow-up chime for a graded move, or nil for ordinary moves (most moves should
  /// be quiet, or the chime stops meaning anything).
  public static func forGrade(_ c: Classification) -> SoundCue? {
    switch c {
    case .brilliant, .great: .good
    case .mistake, .miss, .blunder: .bad
    default: nil
    }
  }
}
