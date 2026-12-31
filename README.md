# Chess Review

A personal iPhone app that reviews chess games: paste a PGN, and Stockfish (running **on the phone**) grades every move, scores accuracy and explains *why* a move was bad, with a step-through line showing exactly where material is lost.

No servers, no accounts, no network calls.

| Summary | Review | "What happens next" |
|---|---|---|
| ![](docs/images/summary.png) | ![](docs/images/review.png) | ![](docs/images/explore.png) |

| Coach | Retry your mistake | Try your own moves |
|---|---|---|
| ![](docs/images/coach.png) | ![](docs/images/retry.png) | ![](docs/images/sandbox.png) |

## Using it

1. In the chess.com app, open a finished game → **Share → PGN → Copy**.
2. In Chess Review tap **+**, then **Paste from clipboard → Review game**.
3. Read the summary, then **Start Review** and step through with ◀ ▶.
4. The coach explains each move in plain words (what it's *for*, then its grade and why). Use **Next key moment** to jump between the moves that mattered.
5. On your own mistakes tap **Retry** and try to find a better move yourself.
6. **Show what happens** plays out the punishment move by move, and **Explain best** walks through the better plan. Press ▶ and the coach explains each move.
7. **Drag any piece** (or tap it, then tap a square) to try your own idea. Stockfish evaluates every position live and shows its best line.
8. **Share** (top right): this move, a board image, your own line, or the whole game as an annotated PGN.

Moves, captures, checks and standout moves have sounds and haptics (Settings → Feel).

Set your chess.com username in ⚙︎ Settings so games where you're Black are shown from your side.

## Building

Needs a Mac with Xcode 26+, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
./scripts/fetch-nnue.sh   # downloads Stockfish's neural networks (~78 MB, checksum-verified)
xcodegen                  # generates ChessReview.xcodeproj from project.yml
open ChessReview.xcodeproj
```

Run the analysis logic's tests (no simulator needed):

```bash
cd Packages/ReviewCore && swift test
```

## Installing on your iPhone (free Apple ID)

One-time setup:

1. **Xcode → Settings → Accounts → +** and sign in with your normal Apple ID. A "Personal Team" appears.
2. `cp Config/Local.xcconfig.example Config/Local.xcconfig` and fill in your Team ID (shown next to the Personal Team) and a unique bundle ID like `com.yourname.chessreview`.
3. Run `xcodegen`, then open the project.
4. Plug in the iPhone and tap **Trust** on the phone. On the phone: **Settings → Privacy & Security → Developer Mode → On** (it restarts).
5. In Xcode pick your iPhone as the run destination and press **▶ Run**.
6. The first launch is blocked: on the phone go to **Settings → General → VPN & Device Management → your Apple ID → Trust**.

### The 7-day limit

Free-account apps stop opening after 7 days. Your saved reviews are **not** lost. To renew, press ▶ Run in Xcode again (about 30 s).

You don't need the cable after the first time: in Xcode go to **Window → Devices and Simulators**, select the phone and tick **Connect via network**. After that, renewing works over Wi-Fi whenever the Mac and phone are on the same network. With a paid developer account ($99/yr) the limit becomes one year.

## Docs

- [Architecture](docs/ARCHITECTURE.md): how the pieces fit together
- [Decision records](docs/decisions/): why it's built this way
- [Learning log](docs/LEARNING_LOG.md): what was built, in order, and the concepts behind it

## Credits

- [Stockfish 17](https://stockfishchess.org) (GPL-3.0) via [chesskit-engine](https://github.com/chesskit-app/chesskit-engine)
- Chess rules and PGN parsing: [chesskit-swift](https://github.com/chesskit-app/chesskit-swift) (MIT)
- Pieces: "cburnett" set by Colin M.L. Burnett (CC BY-SA 3.0)
- Win% and accuracy formulas published by [Lichess](https://lichess.org/page/accuracy)
