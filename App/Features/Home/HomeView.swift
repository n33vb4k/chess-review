import ReviewCore
import SwiftData
import SwiftUI

struct HomeView: View {
  @Environment(\.modelContext) private var context
  @Query(sort: \SavedReview.createdAt, order: .reverse) private var saved: [SavedReview]
  @AppStorage(SettingsKey.depth) private var depth = 16
  @AppStorage(SettingsKey.username) private var username = ""

  @State private var path: [Route] = []
  @State private var showImport = false
  @State private var showSettings = false
  @State private var analysing: LoadedGame?

  var body: some View {
    NavigationStack(path: $path) {
      Group {
        if saved.isEmpty { emptyState } else { list }
      }
      .background(Theme.background)
      .navigationTitle("Game Review")
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button { showSettings = true } label: { Image(systemName: "gearshape") }
        }
        ToolbarItem(placement: .topBarTrailing) {
          Button { showImport = true } label: { Image(systemName: "plus") }
        }
      }
      .navigationDestination(for: Route.self) { route in
        switch route {
        case .summary(let review):
          SummaryView(review: review)
        case .review(let review, let ply):
          ReviewView(model: ReviewViewModel(review: review, flipped: isFlipped(review), startAt: ply))
        }
      }
    }
    .sheet(isPresented: $showImport) {
      ImportView { game in analysing = game }
    }
    .sheet(isPresented: $showSettings) { SettingsView() }
    .onAppear { if analysing == nil, path.isEmpty { analysing = DemoLaunch.game } }
    .fullScreenCover(item: $analysing) { game in
      AnalyzingView(game: game, depth: depth, userSide: userSide(in: game.info)) { review in
        save(review)
        analysing = nil
        path.append(.summary(review))
        DemoLaunch.afterAnalysis(review, path: &path)
      } onCancel: {
        analysing = nil
      }
    }
  }

  private var emptyState: some View {
    VStack(spacing: 16) {
      Spacer()
      Image(systemName: "checkerboard.rectangle").font(.system(size: 56)).foregroundStyle(Theme.accent)
      Text("Review a game").font(.title2.bold())
      Text("Paste a PGN and Stockfish will grade every move and explain the mistakes, right on your phone.")
        .multilineTextAlignment(.center).foregroundStyle(Theme.textSecondary).padding(.horizontal, 32)
      Button("New review") { showImport = true }
        .buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 48).padding(.top, 8)
      Spacer()
    }
    .frame(maxWidth: .infinity)
  }

  private var list: some View {
    List {
      ForEach(saved) { item in
        Button {
          if let review = item.review { path.append(.summary(review)) }
        } label: {
          ReviewRow(item: item)
        }
        .listRowBackground(Theme.panel)
      }
      .onDelete { offsets in
        for i in offsets { context.delete(saved[i]) }
      }
    }
    .scrollContentBackground(.hidden)
  }

  private func save(_ review: GameReview) {
    if let item = try? SavedReview(review: review) { context.insert(item) }
  }

  private func isFlipped(_ review: GameReview) -> Bool {
    (review.userSide ?? userSide(in: review.game.info)) == .black
  }

  /// Which side the user played, matched by their chess.com username (case-insensitive).
  private func userSide(in info: GameInfo) -> Side? {
    let name = username.trimmingCharacters(in: .whitespaces)
    guard !name.isEmpty else { return nil }
    if info.white.caseInsensitiveCompare(name) == .orderedSame { return .white }
    if info.black.caseInsensitiveCompare(name) == .orderedSame { return .black }
    return nil
  }
}

/// Screens that can be pushed onto the navigation stack. Value-based navigation keeps
/// "where am I" in one array, which makes deep links (and the debug demo) trivial.
enum Route: Hashable {
  case summary(GameReview)
  case review(GameReview, startAt: Int)
}

struct ReviewRow: View {
  let item: SavedReview

  var body: some View {
    HStack {
      VStack(alignment: .leading, spacing: 4) {
        Text("\(item.white) vs \(item.black)").font(.headline).foregroundStyle(.white)
        Text(item.createdAt, format: .dateTime.day().month().year())
          .font(.caption).foregroundStyle(Theme.textSecondary)
      }
      Spacer()
      VStack(alignment: .trailing, spacing: 4) {
        Text(item.result).font(.subheadline.bold()).foregroundStyle(.white)
        Text(String(format: "%.0f / %.0f", item.whiteAccuracy, item.blackAccuracy))
          .font(.caption.monospacedDigit()).foregroundStyle(Theme.textSecondary)
      }
    }
    .padding(.vertical, 4)
  }
}

extension LoadedGame: @retroactive Identifiable {
  public var id: String { pgn }
}
