import Charts
import ReviewCore
import SwiftUI

/// The first screen after analysis: accuracy, an evaluation graph and move-grade counts.
struct SummaryView: View {
  let review: GameReview

  var body: some View {
    ScrollView {
      VStack(spacing: 16) {
        accuracyHeader
        evalGraph
        countsTable
        NavigationLink(value: Route.review(review, startAt: -1)) {
          Text("Start Review")
        }
        .buttonStyle(PrimaryButtonStyle())
      }
      .padding(16)
    }
    .background(Theme.background)
    .navigationTitle("Summary")
    .navigationBarTitleDisplayMode(.inline)
  }

  private var accuracyHeader: some View {
    HStack(spacing: 12) {
      accuracyBox(.white)
      accuracyBox(.black)
    }
  }

  private func accuracyBox(_ side: Side) -> some View {
    let info = review.game.info
    return VStack(spacing: 6) {
      Text(side == .white ? info.white : info.black)
        .font(.subheadline.bold()).lineLimit(1)
      Text(String(format: "%.1f", review.accuracy(for: side)))
        .font(.system(size: 30, weight: .heavy).monospacedDigit())
        .foregroundStyle(side == .white ? Color.black : Color.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(side == .white ? Color.white : Color(hex: 0x1F1E1C), in: RoundedRectangle(cornerRadius: 8))
      Text("Accuracy").font(.caption).foregroundStyle(Theme.textSecondary)
    }
    .padding(12)
    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
  }

  /// White's win% after every move: the shape of the game at a glance.
  private var evalGraph: some View {
    let points = [(0, Accuracy.winPercent(review.startEval, for: .white))]
      + review.moves.map { ($0.ply.index + 1, Accuracy.winPercent($0.evalAfter, for: .white)) }
    let errors = review.moves.filter { [.mistake, .miss, .blunder].contains($0.classification) }
    return Chart {
      ForEach(points, id: \.0) { p in
        AreaMark(x: .value("Ply", p.0), yStart: .value("Base", 0), yEnd: .value("White", p.1))
          .foregroundStyle(Color.white.opacity(0.9))
      }
      RuleMark(y: .value("Even", 50)).foregroundStyle(Theme.textSecondary.opacity(0.5))
      ForEach(errors) { m in
        PointMark(x: .value("Ply", m.ply.index + 1), y: .value("White", Accuracy.winPercent(m.evalAfter, for: .white)))
          .foregroundStyle(m.classification.color)
          .symbolSize(40)
      }
    }
    .chartYScale(domain: 0...100)
    .chartXAxis(.hidden)
    .chartYAxis(.hidden)
    .frame(height: 110)
    .padding(8)
    .background(Color(hex: 0x403D39), in: RoundedRectangle(cornerRadius: 10))
  }

  private var countsTable: some View {
    VStack(spacing: 0) {
      ForEach(Classification.allCases, id: \.self) { c in
        HStack {
          Text("\(review.count(c, for: .white))")
            .font(.body.monospacedDigit().bold()).foregroundStyle(c.color)
            .frame(width: 40)
          Spacer()
          ClassificationBadge(classification: c, size: 20)
          Text(c.title).font(.subheadline).frame(width: 90, alignment: .leading)
          Spacer()
          Text("\(review.count(c, for: .black))")
            .font(.body.monospacedDigit().bold()).foregroundStyle(c.color)
            .frame(width: 40)
        }
        .padding(.vertical, 7)
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
  }
}
