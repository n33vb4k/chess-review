# 0006: Run in Release configuration

**Context.** In the first simulator test the review was stuck at 0%. The engine log
showed Stockfish running at ~100k positions/second, ~20× slower than normal: Debug
builds compile its C++ without optimisation (`-O0`), and a single depth-16 search never
finished.

**Decision.** The scheme's *Run* action uses the **Release** configuration, so ▶ Run
installs a fast build on the phone.

**Trade-off.** Release builds are harder to step through in the debugger. For this app,
a usable engine matters more. Debug-only helpers (`DemoLaunch`) are gated on environment
variables instead of `#if DEBUG`, so they're inert in normal use.
