# 0005: Rule-based explanations that the engine line must confirm

**Context.** The point of the app is to understand *why*. Typical complaint: "it says
I lose a knight and a pawn, but I can't see how."

**Options considered.**
1. *An LLM writes the explanation.* LLMs are poor at calculating chess and will
   confidently invent tactics. Apple's on-device model needs Apple Intelligence, which
   the iPhone 14 Pro Max doesn't have. A cloud LLM breaks the "nothing external" rule.
2. *Rule-based, from engine output.* Less eloquent, but always true.

**Decision.** Option 2, with one rule: **only claim what the engine line proves.**

- `LineNarrator` replays the engine's line and writes one sentence per move ("Black
  plays Nxe5, taking your knight"), keeping a running **material swing** from your
  point of view. The line is trimmed once material settles, so it shows the 3–6 moves
  that matter.
- The **key moment** is the biggest swing in the direction of the outcome, i.e. where
  you actually lose the material.
- `Explainer` adds pattern names (loose piece, fork, check) only when the engine's
  reply actually does that thing.
- If nothing concrete happens, it says so ("Nothing is lost straight away… longer-term
  position") instead of inventing a reason.
- The UI lets you step through both lines on the board, with an arrow previewing the
  next move. That addresses the "I can't see where the loss comes from" problem
  directly.

**Future.** A phone with Apple Intelligence could use Foundation Models to *reword*
these facts more naturally, never to come up with them.
