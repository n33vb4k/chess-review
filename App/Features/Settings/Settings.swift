import SwiftUI

/// User preferences, stored in UserDefaults via @AppStorage.
enum SettingsKey {
  static let depth = "engineDepth"
  static let username = "username"
}

struct SettingsView: View {
  @AppStorage(SettingsKey.depth) private var depth = 16
  @AppStorage(SettingsKey.username) private var username = ""
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("chess.com username", text: $username)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        } header: {
          Text("You")
        } footer: {
          Text("Used to show the board from your side. Never leaves the phone.")
        }
        Section {
          Picker("Engine depth", selection: $depth) {
            Text("Fast (12)").tag(12)
            Text("Standard (16)").tag(16)
            Text("Deep (20)").tag(20)
          }
        } header: {
          Text("Analysis")
        } footer: {
          Text("Deeper is more accurate but slower. Standard reviews a 40-move game in roughly 2–3 minutes.")
        }
        Section("About") {
          LabeledContent("Engine", value: "Stockfish 17 (on-device)")
          LabeledContent("Pieces", value: "cburnett (CC BY-SA 3.0)")
        }
      }
      .navigationTitle("Settings")
      .toolbar { Button("Done") { dismiss() } }
    }
  }
}
