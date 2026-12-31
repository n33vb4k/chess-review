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
  /// Tap-to-move: the picked-up piece and where it can go.
  var selected: Square? = nil
  var targets: [Square] = []

  static func == (a: BoardState, b: BoardState) -> Bool {
    a.fen == b.fen && a.lastMove?.from == b.lastMove?.from && a.lastMove?.to == b.lastMove?.to
      && a.badge == b.badge && a.arrows == b.arrows && a.selected == b.selected && a.targets == b.targets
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

/// Callbacks for moving pieces on the board. Nil = a read-only board (e.g. share image).
struct BoardInteraction {
  var tap: (Square) -> Void
  var canDrag: (Square) -> Bool
  var dragBegan: (Square) -> Void
  var drop: (Square, Square) -> Void
}

struct BoardView: View {
  let state: BoardState
  var flipped = false
  var interaction: BoardInteraction? = nil

  @State private var pieces: [TrackedPiece] = []
  @State private var nextID = 0
  /// The piece being dragged and where the finger is.
  @State private var drag: (from: Square, point: CGPoint)?
  /// A dropped piece is already where it should be: don't slide it there from its old square.
  @State private var skipNextAnimation = false

  var body: some View {
    GeometryReader { geo in
      let size = min(geo.size.width, geo.size.height)
      let sq = size / 8
      ZStack(alignment: .topLeading) {
        squares(sq)
        targetDots(sq)
        ForEach(shownPieces) { tracked in
          let dragging = drag?.from == tracked.piece.square
          Image(assetName(tracked.piece))
            .resizable()
            .frame(width: sq, height: sq)
            .scaleEffect(dragging ? 1.25 : 1)
            .position(dragging ? drag!.point : center(tracked.piece.square, sq))
            .zIndex(dragging ? 1 : 0)
        }
        arrows(sq)
        if let badge = state.badge, let to = state.lastMove?.to {
          let c = center(to, sq)
          ClassificationBadge(classification: badge, size: sq * 0.42)
            .position(x: c.x + sq * 0.38, y: c.y - sq * 0.38)
            .transition(.scale.combined(with: .opacity))
            .id("\(state.fen)-badge")
            .zIndex(2)
        }
      }
      .frame(width: size, height: size)
      .contentShape(Rectangle())
      .gesture(interaction == nil ? nil : dragGesture(sq))
      .simultaneousGesture(interaction == nil ? nil : tapGesture(sq))
    }
    .aspectRatio(1, contentMode: .fit)
    .onAppear { update(animated: false) }
    .onChange(of: state) { update(animated: !skipNextAnimation); skipNextAnimation = false }
    .onChange(of: flipped) { update(animated: false) }
  }

  /// Before onAppear has run (e.g. when rendered straight to an image), draw from the FEN.
  private var shownPieces: [TrackedPiece] {
    if !pieces.isEmpty { return pieces }
    let ps = Position(fen: state.fen)?.pieces ?? []
    return ps.enumerated().map { TrackedPiece(id: -1 - $0.offset, piece: $0.element) }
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

  // MARK: Gestures

  private func tapGesture(_ sq: CGFloat) -> some Gesture {
    SpatialTapGesture().onEnded { value in
      if let s = squareAt(point: value.location, sq) { interaction?.tap(s) }
    }
  }

  private func dragGesture(_ sq: CGFloat) -> some Gesture {
    DragGesture(minimumDistance: 6)
      .onChanged { value in
        if drag == nil {
          guard let from = squareAt(point: value.startLocation, sq), interaction?.canDrag(from) == true else { return }
          interaction?.dragBegan(from)
          drag = (from, value.location)
        } else {
          drag?.point = value.location
        }
      }
      .onEnded { value in
        guard let from = drag?.from else { return }
        if let to = squareAt(point: value.location, sq), to != from, state.targets.contains(to) {
          skipNextAnimation = true
          drag = nil
          interaction?.drop(from, to)
        } else {
          // Not a legal square: the piece springs back.
          withAnimation(.spring(duration: 0.2)) { drag = nil }
          if let to = squareAt(point: value.location, sq), to != from { interaction?.drop(from, to) }
        }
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
              if state.selected == square {
                Rectangle().fill(Theme.selected)
              }
              coordinateLabels(square: square, row: row, col: col, isLight: isLight, sq: sq)
            }
            .frame(width: sq, height: sq)
          }
        }
      }
    }
  }

  /// Dots on empty squares you can move to; rings around pieces you can take.
  private func targetDots(_ sq: CGFloat) -> some View {
    let occupied = Set((Position(fen: state.fen)?.pieces ?? []).map(\.square))
    return ZStack {
      ForEach(state.targets, id: \.self) { t in
        Group {
          if occupied.contains(t) {
            Circle().stroke(Color.black.opacity(0.22), lineWidth: sq * 0.09).frame(width: sq * 0.9, height: sq * 0.9)
          } else {
            Circle().fill(Color.black.opacity(0.22)).frame(width: sq * 0.32, height: sq * 0.32)
          }
        }
        .position(center(t, sq))
      }
    }
    .allowsHitTesting(false)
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

  private func squareAt(point: CGPoint, _ sq: CGFloat) -> Square? {
    let col = Int(point.x / sq), row = Int(point.y / sq)
    guard (0..<8).contains(col), (0..<8).contains(row), point.x >= 0, point.y >= 0 else { return nil }
    return squareAt(row: row, col: col)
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
