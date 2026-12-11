// swift-tools-version: 6.0
// ReviewCore: everything about *understanding* a chess game, with no UI and no engine.
// It can be tested on a Mac with `swift test` (no simulator needed).
import PackageDescription

let package = Package(
  name: "ReviewCore",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [.library(name: "ReviewCore", targets: ["ReviewCore"])],
  dependencies: [
    .package(url: "https://github.com/chesskit-app/chesskit-swift", exact: "0.17.0")
  ],
  targets: [
    .target(name: "ReviewCore", dependencies: [.product(name: "ChessKit", package: "chesskit-swift")]),
    .testTarget(name: "ReviewCoreTests", dependencies: ["ReviewCore"])
  ]
)
