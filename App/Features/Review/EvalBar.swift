import ReviewCore
import SwiftUI

/// Vertical bar: the white part is White's winning chances.
/// Uses win% rather than raw centipawns so +8 and +15 both look "basically won".
struct EvalBar: View {
  let score: Score
  var flipped = false

  var body: some View {
    let white = Accuracy.winPercent(score, for: .white) / 100
    GeometryReader { geo in
      let h = geo.size.height
      ZStack(alignment: flipped ? .top : .bottom) {
        Rectangle().fill(Color(hex: 0x403D39))
        Rectangle().fill(Color.white).frame(height: h * white)
        Text(score.label.replacingOccurrences(of: "+", with: "").replacingOccurrences(of: "-", with: ""))
          .font(.system(size: 9, weight: .bold))
          .foregroundStyle(white >= 0.5 ? Color(hex: 0x403D39) : .white)
          .frame(maxHeight: .infinity, alignment: (white >= 0.5) != flipped ? .bottom : .top)
          .padding(.vertical, 3)
      }
      .animation(.easeInOut(duration: 0.3), value: white)
    }
    .frame(width: 22)
  }
}
