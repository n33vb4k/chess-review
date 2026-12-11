# 0009: Explanations speak from the user's side

**Context.** v1 always called the player who *made the move* "you". When reviewing the
opponent's move, "You play exf6" referred to the opponent, and "+3" was good for them. It
read backwards (reported from a real review while playing Black).

**Decision.**
- The review records `userSide`, matched from the chess.com username in Settings.
- If it's known, sentences say "you" only for the user and name the other side by colour
  ("White plays Nxd4, taking your knight"), and material chips are always from the user's
  side, so **+ is always good for you**.
- If it's unknown, both sides are named by colour and chips count for the side that
  moved, with a caption saying so.
- For the opponent's mistakes the buttons read **"How to punish it"** and **"They should
  have played …"**.
- Wording lives in one small `Voice` type rather than being scattered through
  string templates.

**Consequence.** Reviews saved before this change keep their old wording (`userSide`
decodes as nil). Re-run a game to get the new wording.
