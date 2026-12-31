import ReviewCore
import SwiftUI

/// One place for colours and shared styling, so the look stays consistent.
enum Theme {
  static let background = Color(hex: 0x262421)
  static let panel = Color(hex: 0x312E2B)
  static let panelRaised = Color(hex: 0x3C3936)
  static let textPrimary = Color.white
  static let textSecondary = Color(white: 0.7)
  static let accent = Color(hex: 0x81B64C)      // primary button green

  static let lightSquare = Color(hex: 0xEBECD0)
  static let darkSquare = Color(hex: 0x739552)
  static let lastMove = Color(hex: 0xF5F682).opacity(0.55)
  static let bestArrow = Color(hex: 0x81B64C).opacity(0.85)
  static let selected = Color(hex: 0xF5F682).opacity(0.7)
  static let coach = Color(hex: 0xF0E6D2)          // coach speech bubble
  static let threatArrow = Color(hex: 0xE0533F).opacity(0.85)
}

extension Classification {
  var color: Color {
    switch self {
    case .brilliant: Color(hex: 0x26C2A3)
    case .great: Color(hex: 0x749BBF)
    case .best: Color(hex: 0x81B64C)
    case .excellent: Color(hex: 0x81B64C)
    case .good: Color(hex: 0x95B776)
    case .inaccuracy: Color(hex: 0xF7C631)
    case .mistake: Color(hex: 0xFFA459)
    case .miss: Color(hex: 0xFF7769)
    case .blunder: Color(hex: 0xFA412D)
    }
  }

  /// SF Symbol used inside the round badge.
  var icon: String {
    switch self {
    case .brilliant: "sparkles"
    case .great: "exclamationmark"
    case .best: "star.fill"
    case .excellent: "hand.thumbsup.fill"
    case .good: "checkmark"
    case .inaccuracy: "questionmark"
    case .mistake: "questionmark"
    case .miss: "xmark"
    case .blunder: "exclamationmark.2"
    }
  }
}

/// Round classification badge, as shown on the board and in lists.
struct ClassificationBadge: View {
  let classification: Classification
  var size: CGFloat = 22

  var body: some View {
    ZStack {
      Circle().fill(classification.color)
      if classification == .inaccuracy {
        Text("?!").font(.system(size: size * 0.48, weight: .heavy)).foregroundStyle(.white)
      } else if classification == .blunder {
        Text("??").font(.system(size: size * 0.48, weight: .heavy)).foregroundStyle(.white)
      } else {
        Image(systemName: classification.icon)
          .font(.system(size: size * 0.5, weight: .heavy))
          .foregroundStyle(.white)
      }
    }
    .frame(width: size, height: size)
    .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
  }
}

extension Color {
  init(hex: UInt32) {
    self.init(
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255)
  }
}

struct PrimaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 14)
      .background(Theme.accent.opacity(configuration.isPressed ? 0.75 : 1))
      .foregroundStyle(.white)
      .clipShape(RoundedRectangle(cornerRadius: 10))
      .shadow(color: Color(hex: 0x45753C), radius: 0, y: configuration.isPressed ? 0 : 4)
  }
}
