import ReviewCore
import SwiftUI

struct ReviewView: View {
  @State var model: ReviewViewModel
  @State private var width: CGFloat = 390

  var body: some View {
    VStack(spacing: 0) {
      PlayerBar(review: model.review, side: model.flipped ? .white : .black)
      HStack(spacing: 0) {
        EvalBar(score: model.displayedScore, flipped: model.flipped)
        BoardView(state: model.boardState, flipped: model.flipped)
      }
      .frame(height: max(width - 22, 0))
      PlayerBar(review: model.review, side: model.flipped ? .black : .white)

      MoveListView(model: model)
        .background(Theme.panel)

      ScrollView {
        Group {
          if model.exploring != nil {
            LineExplorerCard(model: model)
          } else {
            CoachCard(model: model)
          }
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .animation(.easeInOut(duration: 0.2), value: model.exploring?.line)
      }

      controls
    }
    .background(Theme.background)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .navigationBarTitleDisplayMode(.inline)
    .navigationTitle("Game Review")
    .onAppear { DemoLaunch.onReviewAppear(model) }
    .toolbar {
      Button { model.flipped.toggle() } label: { Image(systemName: "arrow.up.arrow.down") }
        .accessibilityLabel("Flip board")
    }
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
        .background(prominent ? Theme.accent : Theme.panelRaised, in: RoundedRectangle(cornerRadius: 8))
        .foregroundStyle(.white.opacity(enabled ? 1 : 0.35))
    }
    .disabled(!enabled)
    .buttonRepeatBehavior(.enabled)
  }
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
