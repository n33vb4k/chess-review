# 0011: Move pieces yourself: sandbox, retry and live engine

**Context.** Being told the best move doesn't teach you much. Trying your own idea and
seeing the engine's answer does, as does being asked to find the move yourself before
being shown it. Both need the board to accept moves, and the engine to answer
while you're on the review screen.

**Decision.**
- **Sandbox** (`Variation` in ReviewCore): drag or tap any piece, in any mode, and you branch
  off from whatever is on screen. It works like a text cursor: stepping back and playing a
  different move replaces the rest of the line. Playing the move that's already next just
  steps forward.
- **Live analysis** runs at depth 14 (the review uses 16+) on every sandbox position. A new
  move cancels the previous request. The result is ignored unless it's still for the position
  on screen.
- **Engine queue.** `StockfishEvaluator` is an actor, and actors are *re-entrant*: while
  one `analyse` call is suspended waiting for Stockfish, another can enter. That would have
  overwritten the pending continuation and left the first caller hanging forever. The actor
  now queues callers, and a caller cancelled while queued skips its search.
- **Retry** (`RetryJudge`): on your own mistake/miss/blunder you get the position back.
  The engine's move → "best". Within the *Good* threshold (win% loss < 5) → "good find".
  The game move again → called out. Anything else → "try again" with the size of the loss.
  It uses the same win% scale as grading, so "good" means the same thing in both places.
  The stored `evalBefore` and best move stand in for the original analysis, so only your
  attempt needs a fresh search.
- **Coach ideas** (`MoveIdeas`) describe what a move *does* (develops, castles, attacks,
  takes back, wins a free piece) from the two positions alone. They don't need stored engine
  data, so old saved reviews get them too.
- Promotion in the sandbox is always to a queen. A piece picker is easy to add later, but
  under-promotion almost never matters when you're exploring a game.

**Rejected.**
- *A second engine instance for live analysis:* two Stockfish processes would compete for
  the same CPU cores and double memory (~80 MB of networks). A queue is simpler, and only one
  thing needs the engine at a time anyway.

**Consequence.** Live analysis needs the engine, so it's the slowest part of the screen
(about 0.5–1 s per move on an iPhone 14 Pro Max at depth 14). The UI shows a spinner and
dims the stale score meanwhile.
