import ReviewCore
import SwiftUI
import UIKit

/// Paste a PGN, check it parses, hand the game back.
struct ImportView: View {
  var onReview: (LoadedGame) -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var text = ""
  @State private var error: String?

  var body: some View {
    NavigationStack {
      VStack(alignment: .leading, spacing: 12) {
        Text("In the chess.com app open a finished game, tap Share → PGN → Copy, then paste here.")
          .font(.subheadline).foregroundStyle(Theme.textSecondary)

        TextEditor(text: $text)
          .font(.system(.footnote, design: .monospaced))
          .scrollContentBackground(.hidden)
          .padding(8)
          .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
          .overlay(alignment: .topLeading) {
            if text.isEmpty {
              Text("1. e4 e5 2. Nf3 …").font(.system(.footnote, design: .monospaced))
                .foregroundStyle(Theme.textSecondary.opacity(0.6)).padding(14).allowsHitTesting(false)
            }
          }

        if let error {
          Label(error, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline).foregroundStyle(Classification.mistake.color)
        }

        Button {
          if let s = UIPasteboard.general.string { text = s }
        } label: {
          Label("Paste from clipboard", systemImage: "doc.on.clipboard")
            .frame(maxWidth: .infinity).padding(.vertical, 12)
            .background(Theme.panelRaised, in: RoundedRectangle(cornerRadius: 10))
        }
        .foregroundStyle(.white)

        Button("Review game") { submit() }
          .buttonStyle(PrimaryButtonStyle())
          .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
      .padding(16)
      .background(Theme.background)
      .navigationTitle("New Review")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
    }
  }

  private func submit() {
    do {
      let game = try GameLoader.load(pgn: text)
      dismiss()
      onReview(game)
    } catch {
      self.error = error.localizedDescription
    }
  }
}
