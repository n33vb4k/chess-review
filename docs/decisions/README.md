# Decision records

Short notes on *why* things are the way they are (Architecture Decision Records, or ADRs).
Each one gives the context, the decision, the alternatives that were rejected, and the
consequences. When a decision changes, add a new record that supersedes the old one
instead of rewriting history.

| # | Decision |
|---|---|
| [0001](0001-native-swiftui-on-device-engine.md) | Native SwiftUI app, Stockfish on the device |
| [0002](0002-reviewcore-package.md) | Analysis logic in its own Swift package, engine behind a protocol |
| [0003](0003-xcodegen.md) | XcodeGen generates the project; signing kept out of git |
| [0004](0004-move-classification.md) | Grade moves by win% lost, not centipawns |
| [0005](0005-explanations.md) | Rule-based explanations that the engine line must confirm |
| [0006](0006-release-builds.md) | Run in Release configuration |
| [0007](0007-storage.md) | Store each review as one JSON blob in SwiftData |
| [0008](0008-engine-output-validation.md) | Validate engine output before trusting it |
| [0009](0009-perspective.md) | Explanations speak from the user's side |
| [0010](0010-sounds.md) | Synthesise board sounds in code |
| [0011](0011-sandbox-and-retry.md) | Move pieces yourself: sandbox, retry and live engine |
