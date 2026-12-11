import ReviewCore
import SwiftUI

/// The explanation panel under the board: grade, headline, reasons and line buttons.
struct CoachCard: View {
  let model: ReviewViewModel

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if let move = model.currentMove {
        HStack(spacing: 10) {
          ClassificationBadge(classification: move.classification, size: 28)
          Text(move.explanation.headline)
            .font(.headline)
            .foregroundStyle(move.classification.color)
          Spacer()
          Text(move.evalAfter.label)
            .font(.subheadline.monospacedDigit().bold())
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Theme.panelRaised, in: RoundedRectangle(cornerRadius: 6))
        }
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) {
          if move.explanation.playedLine != nil, move.classification.isError || move.explanation.bestLine == nil {
            lineButton(move.classification.isError ? (model.isOpponentMove ? "How to punish it" : "Show what happens") : "Show the follow-up",
                       icon: "play.fill", kind: .played,
                       tint: move.classification.isError ? Classification.blunder.color : Theme.accent)
          }
          if let best = move.explanation.bestLine?.steps.first {
            lineButton(model.isOpponentMove ? "They should have played \(best.san)" : "Show best: \(best.san)",
                       icon: "star.fill", kind: .best, tint: Theme.accent)
          }
        } }
        ForEach(Array(move.explanation.reasons.enumerated()), id: \.offset) { _, reason in
          HStack(alignment: .top, spacing: 8) {
            Circle().fill(Theme.textSecondary).frame(width: 4, height: 4).padding(.top, 7)
            Text(reason).font(.subheadline).foregroundStyle(Theme.textPrimary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      } else {
        Text("Starting position").font(.headline)
        Text("Step through the game with the arrows, or tap any move below.")
          .font(.subheadline).foregroundStyle(Theme.textSecondary)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(14)
    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
  }

  private func lineButton(_ title: String, icon: String, kind: LineKind, tint: Color) -> some View {
    Button { model.explore(kind) } label: {
      Label(title, systemImage: icon)
        .font(.subheadline.bold())
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(tint.opacity(0.2), in: Capsule())
        .foregroundStyle(tint)
    }
  }
}

/// Shown instead of the coach card while stepping through an engine line.
/// Lists every move of the line with a running material count, so a summary like
/// "you lose a knight and a pawn" can be checked move by move.
struct LineExplorerCard: View {
  let model: ReviewViewModel

  var body: some View {
    if let e = model.exploring {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Label(e.kind == .played ? "What happens next"
                : (model.isOpponentMove ? "What \(model.currentMove?.ply.side.name ?? "they") should have played" : "The better plan"),
                systemImage: e.kind == .played ? "play.fill" : "star.fill")
            .font(.headline)
            .foregroundStyle(e.kind == .played ? Classification.mistake.color : Theme.accent)
          Spacer()
          Button("Back to game") { model.stopExploring() }
            .font(.subheadline.bold())
        }
        Text(e.line.summary)
          .font(.subheadline.weight(.semibold))
          .fixedSize(horizontal: false, vertical: true)

        ScrollViewReader { proxy in
          ScrollView {
            VStack(spacing: 4) {
              ForEach(e.line.steps) { step in
                stepRow(step, current: step.index == e.step)
                  .id(step.index)
              }
            }
          }
          .frame(maxHeight: 190)
          .onChange(of: e.step) { _, s in withAnimation { proxy.scrollTo(max(s, 0), anchor: .center) } }
        }
        Text("Use ◀ ▶ to step through. Green arrows are \(model.materialOwner == "you" ? "your" : model.materialOwner + "'s") moves, red arrows the other side's. +/− is material for \(model.materialOwner).")
          .font(.caption).foregroundStyle(Theme.textSecondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(14)
      .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
    }
  }

  private func stepRow(_ step: LineStep, current: Bool) -> some View {
    HStack(alignment: .top, spacing: 8) {
      Text(step.san)
        .font(.subheadline.monospaced().bold())
        .frame(width: 62, alignment: .leading)
      Text(step.narration)
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
      MaterialChip(value: step.materialSwing)
    }
    .padding(8)
    .background(current ? Theme.panelRaised : .clear, in: RoundedRectangle(cornerRadius: 8))
    .overlay(alignment: .leading) {
      if step.isKeyMoment {
        RoundedRectangle(cornerRadius: 2).fill(Classification.inaccuracy.color).frame(width: 3)
      }
    }
  }
}

/// "+3" / "−4" / "=" material change relative to the start of the line.
struct MaterialChip: View {
  let value: Int
  var body: some View {
    Text(value == 0 ? "=" : (value > 0 ? "+\(value)" : "−\(-value)"))
      .font(.caption.monospacedDigit().bold())
      .frame(minWidth: 30)
      .padding(.vertical, 3)
      .background((value < 0 ? Classification.blunder.color : value > 0 ? Theme.accent : Theme.panelRaised).opacity(0.3),
                  in: RoundedRectangle(cornerRadius: 5))
  }
}
