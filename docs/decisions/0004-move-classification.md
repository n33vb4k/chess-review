# 0004: Grade moves by win% lost, not centipawns

**Context.** Engines report centipawns (cp). A 200 cp drop means very different
things at +0.3 (now losing) and +9.0 (still totally winning).

**Decision.** Convert cp to *win%* for the side that moved using Lichess's published
logistic curve:

    win% = 50 + 50 · (2 / (1 + e^(−0.00368208 · cp)) − 1)

then grade by the win% lost compared with the engine's best move:

| win% lost | grade |
|---|---|
| played the engine's move | Best |
| < 2 | Excellent |
| < 5 | Good |
| < 10 | Inaccuracy |
| < 20 | Mistake |
| ≥ 20 | Blunder |

Extra rules:
- **Great**: you played the best move and the second-best was ≥ 10 win% worse (an
  "only move"). Obvious recaptures are excluded.
- **Brilliant**: a good move that leaves a minor piece or better where it can be taken
  cheaply (a sacrifice), while you're not losing and not already completely winning.
- **Miss**: a mistake or blunder right after the opponent erred, where you're still
  OK: you didn't punish their error.
- **Missed mate → Miss** (added after v1): if you had a forced mate in ≤ 5 and your
  move doesn't keep one, it's at least a Miss. Win% alone can't see this: going from
  "mate in 2" to "+12" only drops ~3 win%, which would otherwise be graded *Good*.
  A slower mate still counts as fine.

Per-move accuracy is `103.1668 · e^(−0.04354 · loss) − 3.1669`. Game accuracy is the
average of the arithmetic and harmonic means, so a single blunder weighs more.

**Caveats.** chess.com's exact formula is private, so the numbers won't match it
exactly. The thresholds are constants in `MoveClassifier.Thresholds`, ready to tune.
Stockfish is multi-threaded and therefore not fully deterministic: re-running a review
can shift accuracy by a fraction of a percent.
