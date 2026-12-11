# 0008: Validate engine output before trusting it

**Context.** On a real game, a "better plan" line ended with the side it was
recommending a move for losing a queen (net −8), which is impossible if the move was really
best. Two library behaviours combine to allow this:

1. `chesskit-engine` delivers each line of Stockfish output through its own `Task`, so
   lines can arrive **out of order**: the final, deepest result may come after
   `bestmove`, and leftovers from the previous search can arrive after the next one
   starts.
2. ChessKit's `Board.move` checks that a move is legal for the piece but **not whose turn
   it is**, so a stale line from a different position could partly "apply" and be
   narrated as nonsense.

**Decision.**
- `MoveApplier` refuses moves for the side not on move.
- `StockfishEvaluator` keeps an output line only if (a) it's at least as deep as the line
  already stored and (b) every move of it is legal from the position actually requested.
  Stale output from the previous position almost always fails (b) immediately, because
  consecutive positions have different sides to move.
- If every line of a search is filtered out, the search is retried once rather than
  returning an empty result (which would read as "equal position").

**Lesson.** Treat data crossing a boundary (another library, a process, a network) as
untrusted and validate it where it enters. Here, "is this line legal from this position?"
is cheap and catches a whole class of ordering bugs without having to fix the library.
