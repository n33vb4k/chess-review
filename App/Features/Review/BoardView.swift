import ChessKit
import ReviewCore
import SwiftUI

/// An arrow drawn on the board, e.g. the engine's best move.
struct BoardArrow: Hashable {
  var from: Square
  var to: Square
  var color: Color
}

/// Everything the board needs to draw one frame. Pure data, so the board is a
/// simple function of state (no hidden logic in the view).
struct BoardState: Equatable {
  var fen: String
  var lastMove: (from: Square, to: Square)?
  var badge: Classification?
  var arrows: [BoardArrow] = []

  static func == (a: BoardState, b: BoardState) -> Bool {
    a.fen == b.fen && a.lastMove?.from == b.lastMove?.from && a.lastMove?.to == b.lastMove?.to
      && a.badge == b.badge && a.arrows == b.arrows
  }

  static func squares(ofUCI uci: String?) -> (from: Square, to: Square)? {
    guard let uci, uci.count >= 4 else { return nil }
    return (Square(String(uci.prefix(2))), Square(String(uci.dropFirst(2).prefix(2))))
  }
}

/// A piece with a stable identity across positions, so SwiftUI can *slide* it
/// instead of making it vanish and reappear. Sliding is what lets you follow a line.
struct TrackedPiece: Identifiable, Equatable {
  let id: Int
  var piece: Piece
}

/// Matches pieces in the new position to pieces in the old one:
/// same piece on the same square keeps its id; otherwise the nearest unmatched piece
/// of the same kind and colour is assumed to have moved there. Anything left over in
/// the old position was captured.
enum PieceTracker {
  static func track(_ newPieces: [Piece], previous: [TrackedPiece], nextID: inout Int) -> [TrackedPiece] {
    var unmatched = previous
    var result: [TrackedPiece] = []
    var leftovers: [Piece] = []

    for p in newPieces {
      if let i = unmatched.firstIndex(where: { $0.piece == p }) {
        result.append(TrackedPiece(id: unmatched[i].id, piece: p))
        unmatched.remove(at: i)
      } else {
        leftovers.append(p)
      }
    }
    for p in leftovers {
      // A promoted piece "comes from" a pawn of the same colour.
      let candidates = unmatched.enumerated().filter {
        $0.element.piece.color == p.color && ($0.element.piece.kind == p.kind || $0.element.piece.kind == .pawn)
      }
      if let best = candidates.min(by: { distance($0.element.piece.square, p.square) < distance($1.element.piece.square, p.square) }) {
        result.append(TrackedPiece(id: best.element.id, piece: p))
        unmatched.remove(at: best.offset)
      } else {
        nextID += 1
        result.append(TrackedPiece(id: nextID, piece: p))
      }
    }
    return result
  }

  static func distance(_ a: Square, _ b: Square) -> Int {
    abs(a.file.number - b.file.number) + abs(a.rank.value - b.rank.value)
  }
}

struct BoardView: View {
  let state: BoardState
  var flipped = false

  @State private var pieces: [TrackedPiece] = []
  @State private var nextID = 0

  var body: some View {
    GeometryReader { geo in
      let size = min(geo.size.width, geo.size.height)
      let sq = size / 8
      ZStack(alignment: .topLeading) {
        squares(sq)
        ForEach(pieces) { tracked in
          Image(assetName(tracked.piece))
            .resizable()
            .frame(width: sq, height: sq)
            .position(center(tracked.piece.square, sq))
        }
        arrows(sq)
        if let badge = state.badge, let to = state.lastMove?.to {
          let c = center(to, sq)
          ClassificationBadge(classification: badge, size: sq * 0.42)
            .position(x: c.x + sq * 0.38, y: c.y - sq * 0.38)
            .transition(.scale.combined(with: .opacity))
            .id("\(state.fen)-badge")
        }
      }
      .frame(width: size, height: size)
    }
    .aspectRatio(1, contentMode: .fit)
    .onAppear { update(animated: false) }
    .onChange(of: state) { update(animated: true) }
    .onChange(of: flipped) { update(animated: false) }
  }

  private func update(animated: Bool) {
    guard let position = Position(fen: state.fen) else { return }
    var id = nextID
    let tracked = PieceTracker.track(position.pieces, previous: pieces, nextID: &id)
    nextID = id
    if animated {
      withAnimation(.easeInOut(duration: 0.18)) { pieces = tracked }
    } else {
      pieces = tracked
    }
  }

  // MARK: Drawing

  private func squares(_ sq: CGFloat) -> some View {
    VStack(spacing: 0) {
      ForEach(0..<8, id: \.self) { row in
        HStack(spacing: 0) {
          ForEach(0..<8, id: \.self) { col in
            let square = squareAt(row: row, col: col)
            let isLight = (square.file.number + square.rank.value) % 2 == 1
            ZStack(alignment: .topLeading) {
              Rectangle().fill(isLight ? Theme.lightSquare : Theme.darkSquare)
              if let last = state.lastMove, last.from == square || last.to == square {
                Rectangle().fill(Theme.lastMove)
              }
              coordinateLabels(square: square, row: row, col: col, isLight: isLight, sq: sq)
            }
            .frame(width: sq, height: sq)
          }
        }
      }
    }
  }

  @ViewBuilder
  private func coordinateLabels(square: Square, row: Int, col: Int, isLight: Bool, sq: CGFloat) -> some View {
    let color = isLight ? Theme.darkSquare : Theme.lightSquare
    if col == 0 {
      Text("\(square.rank.value)")
        .font(.system(size: sq * 0.2, weight: .semibold))
        .foregroundStyle(color)
        .padding(.leading, 2)
    }
    if row == 7 {
      Text(square.file.rawValue)
        .font(.system(size: sq * 0.2, weight: .semibold))
        .foregroundStyle(color)
        .frame(width: sq, height: sq, alignment: .bottomTrailing)
        .padding(.trailing, 2)
    }
  }

  private func arrows(_ sq: CGFloat) -> some View {
    ZStack {
      ForEach(state.arrows, id: \.self) { arrow in
        ArrowShape(from: center(arrow.from, sq), to: center(arrow.to, sq), width: sq * 0.18)
          .fill(arrow.color)
      }
    }
    .allowsHitTesting(false)
  }

  private func squareAt(row: Int, col: Int) -> Square {
    let file = flipped ? 7 - col : col
    let rank = flipped ? row : 7 - row
    return Square("\(Array("abcdefgh")[file])\(rank + 1)")
  }

  private func center(_ s: Square, _ sq: CGFloat) -> CGPoint {
    let col = flipped ? 8 - s.file.number : s.file.number - 1
    let row = flipped ? s.rank.value - 1 : 8 - s.rank.value
    return CGPoint(x: (CGFloat(col) + 0.5) * sq, y: (CGFloat(row) + 0.5) * sq)
  }

  private func assetName(_ p: Piece) -> String {
    let kind = p.kind == .pawn ? "P" : p.kind.rawValue
    return (p.color == .white ? "w" : "b") + kind
  }
}

/// A filled arrow from one square centre to another.
struct ArrowShape: Shape {
  var from: CGPoint
  var to: CGPoint
  var width: CGFloat

  func path(in rect: CGRect) -> Path {
    let dx = to.x - from.x, dy = to.y - from.y
    let length = max(hypot(dx, dy), 1)
    let ux = dx / length, uy = dy / length          // direction
    let px = -uy, py = ux                            // perpendicular
    let head = width * 2.2
    let shaftEnd = CGPoint(x: to.x - ux * head, y: to.y - uy * head)
    let start = CGPoint(x: from.x + ux * width, y: from.y + uy * width)
    let w = width / 2

    var p = Path()
    p.move(to: CGPoint(x: start.x + px * w, y: start.y + py * w))
    p.addLine(to: CGPoint(x: shaftEnd.x + px * w, y: shaftEnd.y + py * w))
    p.addLine(to: CGPoint(x: shaftEnd.x + px * w * 2.4, y: shaftEnd.y + py * w * 2.4))
    p.addLine(to: to)
    p.addLine(to: CGPoint(x: shaftEnd.x - px * w * 2.4, y: shaftEnd.y - py * w * 2.4))
    p.addLine(to: CGPoint(x: shaftEnd.x - px * w, y: shaftEnd.y - py * w))
    p.addLine(to: CGPoint(x: start.x - px * w, y: start.y - py * w))
    p.closeSubpath()
    return p
  }
}
