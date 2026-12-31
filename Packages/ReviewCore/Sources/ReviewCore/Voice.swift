/// Decides how sentences refer to each side.
///
/// If we know which side the user played, that side is "you" and the other is named by
/// colour ("White plays Nxe5, taking your knight"). If we don't know, both sides are
/// named by colour. The first version always called the *mover* "you", which read
/// backwards when reviewing the opponent's moves (see docs/decisions/0009).
public struct Voice: Sendable, Hashable {
  public var user: Side?
  public init(user: Side?) { self.user = user }

  public func isYou(_ s: Side) -> Bool { s == user }
  /// "You" / "White" (sentence start)
  public func subject(_ s: Side) -> String { isYou(s) ? "You" : s.name }
  /// "you" / "White" (mid-sentence)
  public func subj(_ s: Side) -> String { isYou(s) ? "you" : s.name }
  /// "your" / "White's"
  public func poss(_ s: Side) -> String { isYou(s) ? "your" : "\(s.name)'s" }
  /// Possessive when the same side is already the subject: "you moved your…" / "White moved their…"
  public func own(_ s: Side) -> String { isYou(s) ? "your" : "their" }
  /// "Your" / "White's"
  public func Poss(_ s: Side) -> String { isYou(s) ? "Your" : "\(s.name)'s" }
  /// Verb agreement: "you play" / "White plays".
  public func verb(_ s: Side, _ base: String) -> String {
    guard !isYou(s) else { return base }
    switch base {
    case "have": return "has"
    case "don't": return "doesn't"
    default: return base + "s"
    }
  }
}
