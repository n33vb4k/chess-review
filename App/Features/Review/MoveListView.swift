import ReviewCore
import SwiftUI

/// Horizontal strip of moves; tap to jump. Errors show their badge.
struct MoveListView: View {
  let model: ReviewViewModel

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 2) {
          ForEach(model.review.moves) { move in
            if move.ply.side == .white || move.ply.index == 0 {
              Text(move.ply.side == .white ? "\(move.ply.moveNumber)." : "\(move.ply.moveNumber)...")
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .padding(.leading, 6)
            }
            Button { model.go(to: move.ply.index) } label: {
              HStack(spacing: 3) {
                if move.classification != .good && move.classification != .excellent && move.classification != .best {
                  ClassificationBadge(classification: move.classification, size: 14)
                }
                Text(move.ply.san).font(.subheadline.bold())
              }
              .padding(.horizontal, 6).padding(.vertical, 5)
              .background(model.currentIndex == move.ply.index && model.exploring == nil && model.sandbox == nil && model.retry == nil ? Theme.panelRaised : .clear,
                          in: RoundedRectangle(cornerRadius: 5))
            }
            .foregroundStyle(Theme.textPrimary)
            .id(move.ply.index)
          }
        }
        .padding(.horizontal, 8)
      }
      .onChange(of: model.currentIndex) { _, i in withAnimation { proxy.scrollTo(max(i, 0), anchor: .center) } }
    }
    .frame(height: 36)
  }
}
