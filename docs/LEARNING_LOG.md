# Learning log

A running diary of what was built, in order, and the ideas behind each step. Newest at the bottom.

---

## 2026-12-11: v1, from nothing to a working review

### 1. Picking the libraries before writing code
Read the source of the two libraries before committing to them:
- `chesskit-swift` (rules, PGN, FEN) and `chesskit-engine` (Stockfish wrapper).
- Pinned **exact versions** (0.17.0 / 0.7.0). Pre-1.0 libraries can break their API in
  any release, so "latest" would mean surprise breakage.
- Found a quirk by reading the code: the engine wrapper defaults to one thread
  (`min(1, …)` where `max` was intended). We pass the core count explicitly.

**Lesson:** reading a dependency's source for 10 minutes is cheap insurance.

### 2. Core logic first, as a testable package
Wrote `ReviewCore` with tests *before* any UI. The first test run caught a real
misunderstanding: a fork test expected −9 (a queen) but got −10, because the knight
also captured a pawn on f7. The code was right and the test was wrong, so the test was
fixed. Tests check your mental model, not just the code.

Concepts:
- **FEN** = a position as text. **SAN** = human notation (`Nf3`). **UCI** = engine
  notation (`g1f3`). The app converts between them constantly.
- **Normalise at the boundary:** engines report scores from the side-to-move's view.
  Convert to White's view once, when the data enters, and nothing downstream has to
  think about it.
- **Pure functions** (`ReviewBuilder.build`): same input, same output, no I/O, so they
  are trivial to test.

### 3. Wrapping a message-based engine in async/await
Stockfish talks over text streams (UCI): you send `go depth 16`, then lines come back
over time until `bestmove`. `StockfishEvaluator` (an `actor`) turns that into
`try await analyse(fen:)`:
one reader task consumes all responses; each request parks a `CheckedContinuation`; on
`bestmove` the reader resumes it. A timeout resumes it with an error if the engine dies.

**Pattern name:** bridging callback/stream APIs to structured concurrency.

### 4. The 0% bug
First run: progress stuck at 0%. Instead of guessing, turned on engine logging and read
the output. The engine *was* working, just 20× slow: Debug builds don't optimise C++.
Fix: run Release builds (ADR 0006).

**Lesson:** when something "hangs", find out whether it's dead or slow before
changing anything. Logs answer that in a minute.

### 5. UI: state in, pixels out
- `BoardView` draws from a `BoardState` value (FEN, last move, arrows, badge), so the
  board has no logic of its own.
- **Piece tracking** gives each piece a stable id across positions (same piece, same
  square, same id; otherwise the nearest piece of that type moved there), so SwiftUI
  animates moves as slides. That makes engine lines readable.
- Value-based navigation (`[Route]`) keeps "where am I" in one array, which makes
  jumping straight to a screen easy (used for screenshots).

### 6. The "why" feature
Two fixes after looking at real output in the simulator:
- The key moment picked a *recapture* (largest capture) instead of the move where you
  lose material. It now ranks by movement in the direction of the outcome.
- The line buttons were below the fold, so they moved up under the headline.

**Lesson:** look at the real screen with real data. Both bugs passed the unit tests.

---

## 2026-12-11: missed checkmates

**Question:** "Will it tell me if I missed a mate?" Only sometimes, it turned out. If you
were still crushing afterwards, win% barely moved (100% → 97%), so the move was graded
*Good* and the mate was never mentioned.

**Fix:** a special rule on top of the win% thresholds: missing a forced mate in ≤ 5 is
always at least a *Miss*, and the explanation says "You had checkmate in one here and
missed it. Better was Ra8#." (ADR 0004 updated.)

**Lesson:** a single metric (win%) is a good default but has blind spots at the
extremes. When a metric disagrees with what a human cares about, add an explicit,
tested rule instead of bending the thresholds for everyone. The test reproduces the exact
case (back-rank mate missed while +12) so the gap can't quietly come back.

---

## 2026-12-11: first real game on the phone

Two bugs found within minutes of using a real game. Neither was caught by tests or
the simulator demo.

**1. "The better plan loses a queen?!"** A recommended line ended at net −8 for the
side it was recommended to. That's impossible for a best move, so the data had to be
wrong, not the chess. Reading the engine wrapper showed it emits each output line from
a separate Task (so order isn't guaranteed), and ChessKit doesn't check whose turn it
is. Fix: validate engine output where it enters (legal from *this* position, deepest
wins). ADR 0008.

**2. "Who is 'you'?"** The narration called the mover "you", which reads backwards on
the opponent's moves. Fix: a `Voice` type, plus the user's side from their username.
ADR 0009.

**Also:** the simulator check first showed the *old* build, because setting the
personal bundle ID made it a different app on the simulator. Check you're testing what
you think you're testing.

**Lessons.**
- An impossible result is a gift: it proves a bug exists and narrows where to look.
- Validate data at boundaries instead of trusting a library's ordering guarantees.
- Real users find the gaps that synthetic tests can't. Ship early, look at real output.

---

## 2026-12-11: phone locked mid-analysis

Locking the phone made iOS suspend the app *and* Stockfish. On wake, the 45 s safety
timeout fired straight away, and the code tried to reuse the half-alive engine, so the
next review stuck at 0% until the app was killed.

**Fixes:** keep the screen awake while analysing; on timeout throw the engine away and
build a fresh one; cache finished positions, so an automatic retry carries on where it
stopped instead of starting again.

**Lessons.** Mobile apps get paused at any moment: design long-running work to be
*resumable*, not just restartable. When recovering from a failure, start from a known
clean state rather than trying to repair a component in an unknown state.

---

## Ideas for next time
- Tap a point on the eval graph to jump to that move.
- Live analysis: make your own moves on the board and have the engine evaluate them.
- "Your common mistakes" across saved games (would need ADR 0007 revisited).
- Opening names ("Italian Game") from a small ECO table, and a "Book" grade.
