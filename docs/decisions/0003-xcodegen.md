# 0003: XcodeGen generates the project; signing kept out of git

**Context.** `.xcodeproj` files are large generated XML that conflict badly in git and
hide real changes in diffs.

**Decision.** `project.yml` is the source of truth. `xcodegen` regenerates
`ChessReview.xcodeproj`, which is git-ignored. Personal signing settings (Team ID,
bundle ID) live in `Config/Local.xcconfig`, which is also git-ignored, and are pulled
in with `#include?`.

**Consequences.** After pulling changes, run `xcodegen`. Signing survives
regeneration, and the Team ID never lands in the repo.
