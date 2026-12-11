import SwiftData
import SwiftUI

@main
struct ChessReviewApp: App {
  var body: some Scene {
    WindowGroup {
      HomeView()
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
    }
    .modelContainer(for: SavedReview.self)
  }
}
