import ReviewCore
import SwiftUI
import UIKit

struct ReviewView: View {
  @State var model: ReviewViewModel
  @State private var width: CGFloat = 390
  @State private var sharing: ShareItems?

  var body: some View {
    VStack(spacing: 0) {
      PlayerBar(review: model.review, side: model.flipped ? .white : .black)
      HStack(spacing: 0) {
        EvalBar(score: model.displayedScore, flipped: model.flipped)
        BoardView(state: model.boardState, flipped: model.flipped, interaction: interaction)
      }
      .frame(height: max(width - 22, 0))
      PlayerBar(review: model.review, side: model.flipped ? .black : .white)

      MoveListView(model: model)
        .background(Theme.panel)

      ScrollView {
        Group {
          if model.retry != nil {
            RetryCard(model: model)
          } else if model.sandbox != nil {
            SandboxCard(model: model)
          } else if model.exploring != nil {
            LineExplorerCard(model: model)
          } else {
            CoachCard(model: model)
          }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .animation(.easeInOut(duration: 0.2), value: model.exploring?.line)
      }

      if model.retry == nil, model.sandbox == nil, model.exploring == nil {
        CoachActions(model: model)
          .padding(.horizontal, 10)
          .padding(.top, 8)
          .background(Theme.panel)
      }
      controls
    }
    .background(Theme.background)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .navigationBarTitleDisplayMode(.inline)
    .navigationTitle("Game Review")
    .onAppear { DemoLaunch.onReviewAppear(model) }
    .toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        shareMenu
        Button { model.flipped.toggle() } label: { Image(systemName: "arrow.up.arrow.down") }
          .accessibilityLabel("Flip board")
      }
    }
    .sheet(item: $sharing) { ShareSheet(items: $0.items).presentationDetents([.medium, .large]) }
  }

  private var interaction: BoardInteraction {
    BoardInteraction(
      tap: { model.tap($0) },
      canDrag: { model.canDrag($0) },
      dragBegan: { model.dragBegan($0) },
      drop: { model.move(from: $0, to: $1) })
  }

  // MARK: Sharing

  private var shareMenu: some View {
    Menu {
      if let text = model.shareMoveText {
        Button { share([text]) } label: { Label("Share this move", systemImage: "text.bubble") }
      }
      Button { shareImage() } label: { Label("Share board image", systemImage: "photo") }
      if let text = model.shareSandboxText {
        Button { share([text]) } label: { Label("Share your line", systemImage: "hand.draw") }
      }
      Button { share([ReviewExport.annotatedPGN(model.review)]) } label: {
        Label("Share annotated PGN", systemImage: "doc.text")
      }
      Button { UIPasteboard.general.string = ReviewExport.annotatedPGN(model.review) } label: {
        Label("Copy annotated PGN", systemImage: "doc.on.doc")
      }
    } label: {
      Image(systemName: "square.and.arrow.up")
    }
    .accessibilityLabel("Share")
  }

  private func share(_ items: [Any]) { sharing = ShareItems(items: items) }

  /// Renders the board as it is now, plus a caption, to a picture.
  private func shareImage() {
    let card = ShareCard(state: model.boardState, flipped: model.flipped, caption: caption,
                         score: model.displayedScore)
    let renderer = ImageRenderer(content: card)
    renderer.scale = 3
    guard let image = renderer.uiImage else { return }
    share([image, caption])
  }

  private var caption: String {
    if let text = model.shareSandboxText { return text }
    if let move = model.currentMove {
      var s = "\(move.ply.numberLabel) \(move.ply.san): \(move.classification.title)"
      if move.classification.isError, let best = move.bestMoveSAN { s += ". Best was \(best)" }
      return s
    }
    let info = model.review.game.info
    return "\(info.white) vs \(info.black)"
  }

  private var controls: some View {
    HStack {
      controlButton("backward.end.fill", enabled: model.canGoBack) { model.first() }
      controlButton("chevron.backward", enabled: model.canGoBack) { model.back() }
      controlButton("chevron.forward", enabled: model.canGoForward, prominent: true) { model.forward() }
      controlButton("forward.end.fill", enabled: model.canGoForward) { model.last() }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(Theme.panel)
  }

  private func controlButton(_ icon: String, enabled: Bool, prominent: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.title3.bold())
        .frame(maxWidth: .infinity, minHeight: 44)
        .background((prominent && enabled ? Theme.accent : Theme.panelRaised), in: RoundedRectangle(cornerRadius: 8))
        .foregroundStyle(.white.opacity(enabled ? 1 : 0.35))
    }
    .disabled(!enabled)
    .buttonRepeatBehavior(.enabled)
  }
}

/// The picture that gets shared: board with arrows and badge, eval, and a caption.
struct ShareCard: View {
  let state: BoardState
  let flipped: Bool
  let caption: String
  let score: Score

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 0) {
        EvalBar(score: score, flipped: flipped)
        BoardView(state: BoardState(fen: state.fen, lastMove: state.lastMove, badge: state.badge, arrows: state.arrows),
                  flipped: flipped)
      }
      .frame(width: 382, height: 360)
      Text(caption).font(.headline).foregroundStyle(.white)
        .fixedSize(horizontal: false, vertical: true)
      Text("Chess Review · Stockfish 17").font(.caption).foregroundStyle(Theme.textSecondary)
    }
    .padding(14)
    .frame(width: 410)
    .background(Theme.background)
    .environment(\.colorScheme, .dark)
  }
}

struct ShareItems: Identifiable {
  let id = UUID()
  let items: [Any]
}

/// The system share sheet (Messages, WhatsApp, Save Image…).
struct ShareSheet: UIViewControllerRepresentable {
  let items: [Any]
  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: items, applicationActivities: nil)
  }
  func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct PlayerBar: View {
  let review: GameReview
  let side: Side

  var body: some View {
    let info = review.game.info
    let name = side == .white ? info.white : info.black
    let elo = side == .white ? info.whiteElo : info.blackElo
    HStack(spacing: 8) {
      RoundedRectangle(cornerRadius: 3)
        .fill(side == .white ? Color.white : Color(hex: 0x1F1E1C))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.textSecondary.opacity(0.4)))
        .frame(width: 22, height: 22)
      Text(name).font(.subheadline.bold())
      if let elo { Text("(\(elo))").font(.subheadline).foregroundStyle(Theme.textSecondary) }
      Spacer()
      Text(String(format: "%.1f", review.accuracy(for: side)))
        .font(.subheadline.monospacedDigit().bold())
        .padding(.horizontal, 8).padding(.vertical, 2)
        .background(side == .white ? Color.white : Color(hex: 0x1F1E1C), in: RoundedRectangle(cornerRadius: 4))
        .foregroundStyle(side == .white ? Color.black : Color.white)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
  }
}
