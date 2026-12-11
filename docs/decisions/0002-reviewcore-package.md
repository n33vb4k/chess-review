# 0002: Analysis logic in its own package; engine behind a protocol

**Context.** The interesting logic (grading, explanations) is pure computation, but it
was at risk of getting tangled with SwiftUI views and the engine's async messaging,
which are both hard to test.

**Decision.** Put it in a local Swift package, `ReviewCore`, with no UI or engine
dependency. The engine is reached through a one-method protocol:

```swift
protocol PositionEvaluator { func analyse(fen:depth:lines:) async throws -> PositionAnalysis }
```

The app provides `StockfishEvaluator`; tests provide `FakeEvaluator` with canned answers.

**Why.** This is the *dependency inversion* principle: the high-level policy (how to
review a game) doesn't depend on a low-level detail (which engine, how it's called).
In practice it means `swift test` runs the whole review pipeline on the Mac in
~0.1 s, without a simulator or Stockfish.

**Consequences.** One more folder and a protocol to keep in sync. A package boundary
also forces `public` on anything the app uses, which is a useful check on what the
API really is.
