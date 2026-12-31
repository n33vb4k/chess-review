import ReviewCore
import SwiftUI

/// The coach: a small avatar and a speech bubble that talks you through the move on
/// screen. Plain sentence first ("You develop the knight and attack the pawn on e5"),
/// grade and reasons after, then the things you can do next.
struct CoachBubble<Content: View>: View {
  var tint: Color = Theme.accent
  @ViewBuilder var content: Content

  var body: some View {
    HStack(alignment: .top, spacing: 8) {
      ZStack {
        Circle().fill(tint.opacity(0.25))
        Image(systemName: "graduationcap.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(tint)
      }
      .frame(width: 34, height: 34)
      VStack(alignment: .leading, spacing: 8) { content }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.panelRaised, in: BubbleShape())
    }
  }
}

/// Rounded rectangle with a little tail pointing at the coach avatar.
struct BubbleShape: Shape {
  func path(in rect: CGRect) -> Path {
    var p = Path(roundedRect: rect, cornerRadius: 12)
    p.move(to: CGPoint(x: rect.minX, y: rect.minY + 12))
    p.addLine(to: CGPoint(x: rect.minX - 7, y: rect.minY + 17))
    p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + 24))
    p.closeSubpath()
    return p
  }
}

/// The explanation panel under the board: what the move does, its grade, why, and actions.
struct CoachCard: View {
  let model: ReviewViewModel

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if let move = model.currentMove {
        CoachBubble(tint: move.classification.color) {
          HStack(spacing: 8) {
            ClassificationBadge(classification: move.classification, size: 24)
            Text(move.explanation.headline)
              .font(.headline)
              .foregroundStyle(move.classification.color)
            Spacer()
            Text(move.evalAfter.label)
              .font(.subheadline.monospacedDigit().bold())
              .padding(.horizontal, 8).padding(.vertical, 3)
              .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
          }
          if let idea = model.coachIdea {
            Text(idea).font(.body).foregroundStyle(Theme.textPrimary)
              .fixedSize(horizontal: false, vertical: true)
          }
          ForEach(Array(move.explanation.reasons.enumerated()), id: \.offset) { _, reason in
            HStack(alignment: .top, spacing: 8) {
              Circle().fill(Theme.textSecondary).frame(width: 4, height: 4).padding(.top, 7)
              Text(reason).font(.subheadline).foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
        }
      } else {
        CoachBubble {
          Text("Let's go through your game.").font(.headline)
          Text("Step through with ▶, or jump between the key moments. Drag any piece to try your own ideas: the engine will tell you what it thinks.")
            .font(.subheadline).foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// What you can do on the move on screen, pinned above the ◀ ▶ controls so it's always
/// in reach however long the explanation is.
struct CoachActions: View {
  let model: ReviewViewModel

  var body: some View {
    VStack(spacing: 8) {
      if let move = model.currentMove { actions(move) }
      keyMomentRow
    }
  }

  private func actions(_ move: MoveReview) -> some View {
    ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) {
      if model.canRetry {
        ActionChip(title: "Retry", icon: "arrow.counterclockwise", tint: Classification.great.color, filled: true) {
          model.startRetry()
        }
      }
      if move.explanation.playedLine != nil, move.classification.isError || move.explanation.bestLine == nil {
        ActionChip(title: move.classification.isError ? (model.isOpponentMove ? "How to punish it" : "Show what happens") : "Show the follow-up",
                   icon: "play.fill",
                   tint: move.classification.isError ? Classification.blunder.color : Theme.accent) {
          model.explore(.played)
        }
      }
      if let best = move.explanation.bestLine?.steps.first {
        ActionChip(title: model.isOpponentMove ? "They should play \(best.san)" : "Explain best: \(best.san)",
                   icon: "star.fill", tint: Theme.accent) {
          model.explore(.best)
        }
      }
      ActionChip(title: "Explore", icon: "hand.draw.fill", tint: Theme.textSecondary) { model.startSandbox() }
    } }
  }

  private var keyMomentRow: some View {
    HStack(spacing: 8) {
      Button { model.previousKeyMoment.map(model.go(to:)) } label: {
        Image(systemName: "chevron.left.2").frame(width: 36, height: 32)
      }
      .disabled(model.previousKeyMoment == nil)
      Text(keyMomentLabel)
        .font(.caption.bold())
        .foregroundStyle(Theme.textSecondary)
        .frame(maxWidth: .infinity)
      Button { model.nextKeyMoment.map(model.go(to:)) } label: {
        HStack(spacing: 4) { Text("Next key moment"); Image(systemName: "chevron.right.2") }
          .font(.subheadline.bold())
          .padding(.horizontal, 10).frame(height: 32)
          .background(Theme.panelRaised, in: Capsule())
      }
      .disabled(model.nextKeyMoment == nil)
    }
    .foregroundStyle(Theme.textPrimary)
  }

  private var keyMomentLabel: String {
    if model.keyMoments.isEmpty { return "No key moments: a clean game" }
    if let n = model.keyMomentNumber { return "Key moment \(n) of \(model.keyMoments.count)" }
    return "\(model.keyMoments.count) key moments"
  }
}

/// A pill-shaped action button.
struct ActionChip: View {
  let title: String
  let icon: String
  let tint: Color
  var filled = false
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Label(title, systemImage: icon)
        .font(.subheadline.bold())
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(filled ? tint : tint.opacity(0.2), in: Capsule())
        .foregroundStyle(filled ? .white : tint)
    }
  }
}

/// Lays children out left to right, wrapping onto new lines (so chips never get cut off).
struct FlowRow: Layout {
  var spacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let rows = arrange(width: proposal.width ?? .infinity, subviews)
    let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
    return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var y = bounds.minY
    for row in arrange(width: bounds.width, subviews) {
      var x = bounds.minX
      for i in row.items {
        let size = subviews[i].sizeThatFits(.unspecified)
        subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
        x += size.width + spacing
      }
      y += row.height + spacing
    }
  }

  private func arrange(width: CGFloat, _ subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
    var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
    var current: (items: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
    for i in subviews.indices {
      let size = subviews[i].sizeThatFits(.unspecified)
      let needed = current.items.isEmpty ? size.width : current.width + spacing + size.width
      if needed > width, !current.items.isEmpty {
        rows.append(current)
        current = ([i], size.width, size.height)
      } else {
        current = (current.items + [i], needed, max(current.height, size.height))
      }
    }
    if !current.items.isEmpty { rows.append(current) }
    return rows
  }
}

/// Shown instead of the coach card while stepping through an engine line.
///
/// The walkthrough: the coach explains the *current* move of the line in plain words
/// (what it does, what it takes), and the list below shows the whole line with a running
/// material count so a summary like "you lose a knight" can be checked move by move.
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

        CoachBubble(tint: e.kind == .played ? Classification.mistake.color : Theme.accent) {
          if let step = model.currentLineStep {
            Text("\(step.index + 1) of \(e.line.steps.count): \(step.san)").font(.caption.bold()).foregroundStyle(Theme.textSecondary)
            Text(model.idea(for: step, in: e.line) ?? step.narration)
              .font(.body).fixedSize(horizontal: false, vertical: true)
            if step.isKeyMoment {
              Label("This is the moment that matters.", systemImage: "exclamationmark.circle.fill")
                .font(.subheadline.bold()).foregroundStyle(Classification.inaccuracy.color)
            }
            if step.index == e.line.steps.count - 1 {
              Text(e.line.summary).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
          } else {
            Text(e.line.summary).font(.body).fixedSize(horizontal: false, vertical: true)
            Text("Press ▶ and I'll explain each move.").font(.subheadline).foregroundStyle(Theme.textSecondary)
          }
        }

        ScrollViewReader { proxy in
          ScrollView {
            VStack(spacing: 4) {
              ForEach(e.line.steps) { step in
                stepRow(step, current: step.index == e.step)
                  .id(step.index)
              }
            }
          }
          .frame(maxHeight: 170)
          .onChange(of: e.step) { _, s in withAnimation { proxy.scrollTo(max(s, 0), anchor: .center) } }
        }
        Text("Green arrows are \(model.materialOwner == "you" ? "your" : model.materialOwner + "'s") moves, red arrows the other side's. +/− is material for \(model.materialOwner). Drag a piece to try something else.")
          .font(.caption).foregroundStyle(Theme.textSecondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func stepRow(_ step: LineStep, current: Bool) -> some View {
    HStack(alignment: .top, spacing: 8) {
      Text(step.san)
        .font(.subheadline.monospaced().bold())
        .frame(width: 62, alignment: .leading)
      Text(step.narration)
        .font(.subheadline)
        .foregroundStyle(current ? Theme.textPrimary : Theme.textSecondary)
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

/// Your own analysis: moves you've played on the board, with Stockfish's live opinion.
struct SandboxCard: View {
  let model: ReviewViewModel

  var body: some View {
    if let v = model.sandbox {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Label("Your analysis", systemImage: "hand.draw.fill").font(.headline)
          Spacer()
          Button("Back to game") { model.stopSandbox() }.font(.subheadline.bold())
        }
        Text("Branching off \(model.sandboxOrigin).").font(.caption).foregroundStyle(Theme.textSecondary)

        CoachBubble {
          HStack {
            Text("Engine").font(.caption.bold()).foregroundStyle(Theme.textSecondary)
            Spacer()
            if let live = model.live {
              if live.thinking { ProgressView().controlSize(.small) }
              if let score = live.score {
                Text(score.label).font(.subheadline.monospacedDigit().bold())
                  .padding(.horizontal, 8).padding(.vertical, 3)
                  .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                  .opacity(live.thinking ? 0.5 : 1)
              }
            }
          }
          if let idea = model.sandboxIdea {
            Text(idea).font(.body).fixedSize(horizontal: false, vertical: true)
          } else {
            Text("Drag or tap a piece to play a move. I'll show what the engine thinks after each one.")
              .font(.subheadline).fixedSize(horizontal: false, vertical: true)
          }
          if let live = model.live, !live.thinking, !live.bestLine.isEmpty {
            Text("Best here: \(live.bestLine.joined(separator: " "))")
              .font(.subheadline.monospaced()).foregroundStyle(Theme.accent)
              .fixedSize(horizontal: false, vertical: true)
          } else if case .gameOver = model.live?.score {
            Text("The game is over in this position.").font(.subheadline)
          }
        }

        FlowRow {
          if let live = model.live, !live.thinking, live.bestUCI != nil {
            ActionChip(title: "Play best move", icon: "star.fill", tint: Theme.accent) { model.playEngineMove() }
          }
          if v.cursor > -1 {
            ActionChip(title: "Undo", icon: "arrow.uturn.backward", tint: Theme.textSecondary) { model.back() }
          }
        }

        if !v.steps.isEmpty {
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
              ForEach(v.steps) { step in
                Button { model.seekSandbox(to: step.index) } label: {
                  Text(step.san).font(.subheadline.bold())
                    .padding(.horizontal, 7).padding(.vertical, 5)
                    .background(step.index == v.cursor ? Theme.panelRaised : .clear, in: RoundedRectangle(cornerRadius: 5))
                }
                .foregroundStyle(Theme.textPrimary)
              }
            }
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

/// "Retry": find a better move in a position where you went wrong.
struct RetryCard: View {
  let model: ReviewViewModel

  var body: some View {
    if let r = model.retry {
      let side = r.move.ply.side
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Label("Retry", systemImage: "arrow.counterclockwise").font(.headline)
            .foregroundStyle(Classification.great.color)
          Spacer()
          Button("Back to game") { model.stopRetry() }.font(.subheadline.bold())
        }
        CoachBubble(tint: tint(r.phase)) {
          switch r.phase {
          case .waiting:
            Text("In the game \(model.voice.subj(side)) played \(r.move.ply.san) here. Can you find something better for \(side.name)?")
              .font(.body).fixedSize(horizontal: false, vertical: true)
            if r.tries > 0 { Text("Attempt \(r.tries + 1)").font(.caption).foregroundStyle(Theme.textSecondary) }
          case .checking(let san):
            HStack { ProgressView().controlSize(.small); Text("Checking \(san)…") }
          case .result(let verdict, let san):
            Text(message(verdict, san: san, move: r.move)).font(.body).fixedSize(horizontal: false, vertical: true)
          }
        }
        FlowRow {
          switch r.phase {
          case .result(.best, _), .result(.good, _):
            ActionChip(title: "See the best line", icon: "star.fill", tint: Theme.accent) { model.showRetryAnswer() }
            ActionChip(title: "Next key moment", icon: "chevron.right.2", tint: Theme.textSecondary, filled: false) {
              model.nextKeyMoment.map(model.go(to:)) ?? model.stopRetry()
            }
          case .result:
            ActionChip(title: "Try again", icon: "arrow.counterclockwise", tint: Classification.great.color, filled: true) { model.retryAgain() }
            ActionChip(title: "Show me", icon: "eye.fill", tint: Theme.accent) { model.showRetryAnswer() }
          default:
            ActionChip(title: "Show me", icon: "eye.fill", tint: Theme.accent) { model.showRetryAnswer() }
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func tint(_ p: RetryState.Phase) -> Color {
    switch p {
    case .result(.best, _), .result(.good, _): Theme.accent
    case .result: Classification.mistake.color
    default: Classification.great.color
    }
  }

  private func message(_ v: RetryJudge.Verdict, san: String, move: MoveReview) -> String {
    switch v {
    case .best:
      return "Yes! \(san) is the best move. " + (move.explanation.bestLine?.summary ?? "")
    case .good:
      return "Good find: \(san) keeps the position, even if the engine slightly prefers \(move.bestMoveSAN ?? "another move")."
    case .tryAgain(let loss):
      return "Not quite. \(san) still gives away a lot (about \(Int(loss.rounded()))% of the winning chances). Look for checks, captures and threats first."
    case .sameAsGame:
      return "That's the move from the game. Have another look: what does it leave undefended?"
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
