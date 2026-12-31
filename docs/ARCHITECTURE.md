# Architecture

## The big picture

```
┌──────────────────────────── iPhone ─────────────────────────────┐
│                                                                 │
│  App (SwiftUI)                         ReviewCore (Swift pkg)   │
│  ─────────────                         ──────────────────────   │
│  HomeView ── ImportView ──────────────▶ GameLoader              │
│     │                                   PGN → [Ply]             │
│     ▼                                                           │
│  AnalyzingView ── ReviewRunner ◀──────── ReviewRunner           │
│     │               │  for each position:                       │
│     │               ▼                                           │
│     │     StockfishEvaluator ──── implements ──▶ PositionEvaluator
│     │      (actor, UCI)                          (protocol)     │
│     │               │                                           │
│     │               ▼                                           │
│     │     ChessKitEngine → Stockfish 17 (C++, NNUE)             │
│     │                                                           │
│     │                                   ReviewBuilder           │
│     │                                    ├ MoveClassifier       │
│     │                                    ├ Explainer            │
│     │                                    │  └ LineNarrator      │
│     │                                    └ BoardGeometry        │
│     ▼                                                           │
│  SummaryView → ReviewView (ReviewViewModel)                     │
│     │                                                           │
│  SwiftData: SavedReview (GameReview as JSON)                    │
└─────────────────────────────────────────────────────────────────┘
```

## The two halves

**`Packages/ReviewCore`** is the brain. It knows chess and how to judge moves. It does
*not* know about SwiftUI, Stockfish or the iPhone. Everything in it is plain data in and
plain data out, so it is tested with `swift test` on the Mac in under a second.

**`App/`** is the body: screens, the Stockfish bridge and storage. It depends on
ReviewCore. ReviewCore never depends on the app.

That one-way arrow is the most important design rule in the project. It's why the
tricky logic (grading, explanations) can be tested without a simulator, and why the
engine could be swapped (a different engine, or a fake in tests) without touching it.

## Data flow for one review

1. **Parse.** `GameLoader.load(pgn:)` cleans chess.com's PGN (clock comments etc.), uses
   ChessKit to replay it, and returns `LoadedGame`: a flat list of `Ply` with the FEN
   (position) before and after every move.
2. **Analyse.** `ReviewRunner` asks a `PositionEvaluator` for each of the N+1 positions.
   It requests two lines (MultiPV 2) so it can tell when a move was the *only* good one.
   Positions that are already checkmate or stalemate skip the engine.
3. **Grade.** `MoveClassifier` turns "eval before" (best play) and "eval after" (what you
   played) into win% for the mover. The win% lost decides the grade.
4. **Explain.** `Explainer` builds two lines with `LineNarrator`: *what happens after your
   move* and *what the engine wanted*. Each step gets a sentence and a running material
   count. Pattern checks (loose pieces, forks, checks) choose the wording, but only when
   the engine line confirms them.
5. **Store.** The `GameReview` is encoded to JSON and saved with SwiftData.
6. **Show.** `ReviewViewModel` holds "which move am I on" and which mode the screen is in
   (game → engine line → sandbox → retry), and computes a `BoardState` for the board to
   draw. Sandbox and retry ask `StockfishEvaluator` for fresh evaluations; the actor queues
   requests (ADR 0011).

## Key types

| Type | Where | Role |
|---|---|---|
| `Score` | ReviewCore | Engine eval, always from **White's** view. `.cp`, `.mate`, `.gameOver` |
| `Ply` | ReviewCore | One half-move with SAN, UCI and FENs |
| `PositionAnalysis` | ReviewCore | Engine output for one position (best lines) |
| `Line` / `LineStep` | ReviewCore | A narrated sequence of moves with material swing |
| `MoveReview` / `GameReview` | ReviewCore | The finished result; `Codable` |
| `PositionEvaluator` | ReviewCore | Protocol: "evaluate this FEN". The seam for the engine |
| `StockfishEvaluator` | App | Actor that implements it with on-device Stockfish |
| `ReviewViewModel` | App | Navigation and what the board shows |
| `BoardState` | App | Plain data the board renders from |
| `MoveIdeas` | ReviewCore | "What is this move for?" in one sentence, from two positions |
| `Variation` | ReviewCore | Your own line in the sandbox (legal moves, branch/replace) |
| `RetryJudge` / `KeyMoments` | ReviewCore | Grade a retry; pick the moves worth stopping on |
| `SoundCue` | ReviewCore | Which sound a move makes; `SoundPlayer` (App) plays it |
| `ReviewExport` | ReviewCore | Annotated PGN and share text |

## Concurrency

- `StockfishEvaluator` is an **actor**. The engine streams text responses; one reader task
  consumes them and resumes the continuation of whichever `analyse` call is waiting.
  The actor guarantees the reader and the caller never touch shared state at the same time.
- Analysis runs in a `Task` owned by `AnalysisModel`. Cancel → `Task.checkCancellation()`
  stops between positions.
- UI types are `@MainActor`. The project compiles in Swift 6 language mode (strict
  concurrency), so data races are compile errors rather than runtime bugs.

## Folder map

```
App/
  ChessReviewApp.swift       entry point, SwiftData container
  Design/Theme.swift         colours, badge, button style
  Audio/                     SoundPlayer (synthesised sounds + haptics)
  Engine/                    StockfishEvaluator
  Features/<Screen>/         one folder per screen
  Persistence/               SwiftData model
  Resources/                 asset catalog (pieces, icon), NNUE files (not in git)
Packages/ReviewCore/         analysis logic + tests
Config/                      xcconfig (signing lives in untracked Local.xcconfig)
scripts/                     fetch-nnue.sh, make-icon.swift
project.yml                  XcodeGen spec → ChessReview.xcodeproj
```
