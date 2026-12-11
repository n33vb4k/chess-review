# 0001: Native SwiftUI app, Stockfish on the device

**Context.** A personal iPhone app, one user, no App Store, no accounts. It needs a strong engine.

**Decision.** A native Swift/SwiftUI app with Stockfish 17 compiled into it (via the
`chesskit-engine` package).

**Alternatives.**
- *Flutter/Dart*: cross-platform, but we only target iPhone, and embedding C++ through
  FFI adds a layer for no benefit.
- *Engine on a server*: needs hosting, network and a way to secure it, and costs money.
  A modern iPhone runs Stockfish at millions of positions per second, and the server
  would be slower once the network round-trips are counted.
- *Stockfish in a WebView (WASM)*: works, but is slower than native and makes the whole
  app a web app.

**Consequences.** Works offline and costs nothing to run. The app is ~80 MB because of
the neural network. Stockfish is GPL-3: fine for personal use, but it would matter if the
app were ever distributed.
