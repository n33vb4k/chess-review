import ReviewCore
import SwiftUI

/// Runs the engine over the whole game and reports progress.
@MainActor
@Observable
final class AnalysisModel {
  var progress: Double = 0
  var error: String?
  private var task: Task<Void, Never>?

  func start(game: LoadedGame, depth: Int, userSide: Side?, onDone: @escaping @MainActor (GameReview) -> Void) {
    error = nil
    progress = 0
    let runner = ReviewRunner(evaluator: StockfishEvaluator.shared, depth: depth, userSide: userSide)
    task = Task {
      do {
        let review = try await runner.review(game) { value in
          await MainActor.run { self.progress = value }
        }
        onDone(review)
      } catch is CancellationError {
      } catch {
        self.error = error.localizedDescription
      }
    }
  }

  func cancel() { task?.cancel() }
}

struct AnalyzingView: View {
  let game: LoadedGame
  let depth: Int
  let userSide: Side?
  var onDone: (GameReview) -> Void
  var onCancel: () -> Void

  @State private var model = AnalysisModel()

  var body: some View {
    VStack(spacing: 24) {
      Spacer()
      Image(systemName: "cpu").font(.system(size: 44)).foregroundStyle(Theme.accent)
      Text("\(game.info.white) vs \(game.info.black)").font(.title3.bold())
      if let error = model.error {
        Label(error, systemImage: "exclamationmark.triangle.fill")
          .foregroundStyle(Classification.mistake.color).multilineTextAlignment(.center)
        Button("Try again") { start() }.buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 40)
      } else {
        ProgressView(value: model.progress)
          .tint(Theme.accent)
          .padding(.horizontal, 40)
        Text("Stockfish is analysing \(game.plies.count) moves at depth \(depth)… \(Int(model.progress * 100))%")
          .font(.subheadline).foregroundStyle(Theme.textSecondary)
      }
      Spacer()
      Button("Cancel") { model.cancel(); onCancel() }
        .foregroundStyle(Theme.textSecondary)
        .padding(.bottom, 30)
    }
    .frame(maxWidth: .infinity)
    .background(Theme.background)
    .onAppear(perform: start)
  }

  private func start() {
    model.start(game: game, depth: depth, userSide: userSide) { onDone($0) }
  }
}
