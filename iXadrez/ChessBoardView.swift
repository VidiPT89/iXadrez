import SwiftUI

let pieceImageName: [PieceType: String] = [
    .king: "piece_k", .queen: "piece_q", .rook: "piece_r",
    .bishop: "piece_b", .knight: "piece_n", .pawn: "piece_p",
]

let whitePieceGradient = LinearGradient(colors: [.white, Color(hex: 0xD3D7E4)], startPoint: .top, endPoint: .bottom)
let blackPieceGradient = LinearGradient(colors: [Color(hex: 0x4A4F5E), Color(hex: 0x14151B)], startPoint: .top, endPoint: .bottom)

/// The fill of a piece: its gradient, shaded from inside so the flat silhouette reads as a solid
/// object lit from the top left.
func pieceStyle(_ color: PieceColor, size: CGFloat) -> AnyShapeStyle {
    if color == .white {
        return AnyShapeStyle(whitePieceGradient
            .shadow(.inner(color: Color(hex: 0x4A5070, opacity: 0.6), radius: size * 0.06, x: -size * 0.045, y: -size * 0.06)))
    }
    return AnyShapeStyle(blackPieceGradient
        .shadow(.inner(color: Color.white.opacity(0.42), radius: size * 0.045, x: size * 0.04, y: size * 0.055)))
}

/// One piece drawn on its own, outside the board: captured pieces, promotion choices, avatars.
struct PieceIcon: View {
    let type: PieceType
    let color: PieceColor
    var size: CGFloat = 24

    var body: some View {
        Image(pieceImageName[type] ?? "piece_p")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(pieceStyle(color, size: size))
            // A rim of the opposite tone keeps either color readable on the surfaces of the app, dark or light.
            .shadow(color: color == .white ? Color(hex: 0x14151B).opacity(0.9) : Color.white.opacity(0.95), radius: 0.6)
            .shadow(color: color == .white ? .clear : Color.white.opacity(0.55), radius: 1.4)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A single on-board piece with a stable identity, so SwiftUI can animate it sliding
/// from its old square to its new one instead of popping in and out.
struct PieceInstance: Identifiable, Equatable {
    let id: UUID
    var type: PieceType
    let color: PieceColor
    var square: Square

    static func fresh(from board: Board) -> [PieceInstance] {
        var result: [PieceInstance] = []
        for r in 0..<8 {
            for c in 0..<8 {
                if let p = board[r][c] {
                    result.append(PieceInstance(id: UUID(), type: p.type, color: p.color, square: Square(r: r, c: c)))
                }
            }
        }
        return result
    }
}

/// Reusable 8x8 board renderer, shared by the game, the Coach, the exercises and the lessons.
struct ChessBoardView: View {
    let pieces: [PieceInstance]
    var selected: Square? = nil
    var legalTargets: [Move] = []
    var lastMove: (from: Square, to: Square)? = nil
    var checkSquare: Square? = nil
    /// A suggested move: the piece to move in green and, once the destination is known, an arrow to it.
    var hint: (from: Square, to: Square?)? = nil
    var flipped: Bool = false
    /// A small picture of a position: no coordinates, no touches, nothing for VoiceOver.
    var decorative: Bool = false
    var onTap: (Square) -> Void = { _ in }
    /// Which pieces can be picked up; none by default, so read-only boards stay still.
    var canDrag: (PieceInstance) -> Bool = { _ in false }
    var onDragStart: (Square) -> Void = { _ in }
    var onDrop: (_ from: Square, _ to: Square) -> Void = { _, _ in }

    @ObservedObject private var loc = Loc.shared
    @ObservedObject private var settings = AppSettings.shared
    @GestureState private var drag: (id: UUID, offset: CGSize)? = nil

    private static let lastMoveTint = Color(hex: 0xFFD84D)
    private static let mark = Color(hex: 0x0B0C10)
    // The marks on the board keep their colors in the light appearance: the squares don't change with it.
    private static let selectedTint = Color(hex: 0x41D6F7)
    private static let hintTint = Color(hex: 0x4ADE9A)

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let cell = size / 8
            let radius = max(4, size * 0.028)

            ZStack {
                VStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { displayRow in
                        HStack(spacing: 0) {
                            ForEach(0..<8, id: \.self) { displayCol in
                                let (r, c) = flipped ? (7 - displayRow, 7 - displayCol) : (displayRow, displayCol)
                                squareBackground(r: r, c: c, cellSize: cell)
                            }
                        }
                    }
                }

                if let hint, let to = hint.to {
                    arrow(from: position(for: hint.from, cellSize: cell), to: position(for: to, cellSize: cell), cell: cell)
                }

                ForEach(pieces) { piece in
                    let dragging = drag?.id == piece.id
                    pieceView(piece, cellSize: cell)
                        .scaleEffect(dragging ? 1.35 : 1)
                        .offset(dragging ? drag!.offset : .zero)
                        .position(position(for: piece.square, cellSize: cell))
                        .zIndex(dragging ? 1 : 0)
                        .gesture(dragGesture(piece, cellSize: cell), including: canDrag(piece) ? .all : .none)
                        .allowsHitTesting(canDrag(piece))
                        .accessibilityHidden(true)
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .shadow(color: .black.opacity(decorative ? 0.25 : 0.45), radius: decorative ? 6 : 18, x: 0, y: decorative ? 3 : 10)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .allowsHitTesting(!decorative)
        .accessibilityHidden(decorative)
    }

    /// Only pieces that can move take the drag, so swiping elsewhere on the board still scrolls the page.
    private func dragGesture(_ piece: PieceInstance, cellSize: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($drag) { value, state, _ in state = (piece.id, value.translation) }
            .onChanged { _ in if selected != piece.square { onDragStart(piece.square) } }
            .onEnded { value in
                let start = position(for: piece.square, cellSize: cellSize)
                let col = Int(((start.x + value.translation.width) / cellSize).rounded(.down))
                let row = Int(((start.y + value.translation.height) / cellSize).rounded(.down))
                guard (0..<8).contains(row), (0..<8).contains(col) else { return }
                onDrop(piece.square, flipped ? Square(r: 7 - row, c: 7 - col) : Square(r: row, c: col))
            }
    }

    private func position(for square: Square, cellSize: CGFloat) -> CGPoint {
        let (r, c) = flipped ? (7 - square.r, 7 - square.c) : (square.r, square.c)
        return CGPoint(x: (CGFloat(c) + 0.5) * cellSize, y: (CGFloat(r) + 0.5) * cellSize)
    }

    private func arrow(from: CGPoint, to: CGPoint, cell: CGFloat) -> some View {
        let angle = atan2(to.y - from.y, to.x - from.x)
        let head = cell * 0.42
        // The shaft stops where the head begins, so the tip stays sharp.
        let shaftEnd = CGPoint(x: to.x - cos(angle) * head * 0.8, y: to.y - sin(angle) * head * 0.8)
        return ZStack {
            Path { p in
                p.move(to: from)
                p.addLine(to: shaftEnd)
            }
            .stroke(Self.hintTint, style: StrokeStyle(lineWidth: cell * 0.17, lineCap: .round))
            Path { p in
                p.move(to: to)
                p.addLine(to: CGPoint(x: to.x - cos(angle - 0.5) * head, y: to.y - sin(angle - 0.5) * head))
                p.addLine(to: CGPoint(x: to.x - cos(angle + 0.5) * head, y: to.y - sin(angle + 0.5) * head))
                p.closeSubpath()
            }
            .fill(Self.hintTint)
        }
        .opacity(0.88)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func pieceView(_ piece: PieceInstance, cellSize: CGFloat) -> some View {
        Image(pieceImageName[piece.type] ?? "piece_p")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(pieceStyle(piece.color, size: cellSize * 0.8))
            // A thin rim of the opposite tone, then a soft drop shadow that lifts the piece off the square.
            .shadow(color: piece.color == .white ? Color(hex: 0x14151B).opacity(0.9) : Color.white.opacity(0.7), radius: 0.5)
            .shadow(color: .black.opacity(0.35), radius: 1.5, x: 0, y: 1.5)
            .padding(cellSize * 0.1)
            .frame(width: cellSize, height: cellSize)
            .contentShape(Rectangle())
            .onTapGesture { onTap(piece.square) }
    }

    @ViewBuilder
    private func squareBackground(r: Int, c: Int, cellSize: CGFloat) -> some View {
        let isLight = (r + c) % 2 == 0
        let sq = Square(r: r, c: c)
        let isSelected = selected == sq
        let isLast = lastMove.map { $0.from == sq || $0.to == sq } ?? false
        let isCheck = checkSquare == sq
        let isHint = hint.map { $0.from == sq || $0.to == sq } ?? false
        let target = legalTargets.first { $0.to == sq }
        let theme = settings.boardTheme
        let showMark = settings.showLegalMoves

        let square = ZStack {
            isLight ? theme.light : theme.dark

            if isSelected {
                Self.selectedTint.opacity(0.62)
            } else if isHint {
                Self.hintTint.opacity(0.58)
            } else if isLast {
                Self.lastMoveTint.opacity(0.48)
            }
            if isCheck {
                RadialGradient(colors: [Color(hex: 0xFF3B4E), Color(hex: 0xFF3B4E, opacity: 0.55), .clear],
                               center: .center, startRadius: 0, endRadius: cellSize * 0.62)
            }

            if let target, showMark {
                if target.capture {
                    Circle().stroke(Self.mark.opacity(0.3), lineWidth: cellSize * 0.085).padding(cellSize * 0.045)
                } else {
                    Circle().fill(Self.mark.opacity(0.26)).frame(width: cellSize * 0.3, height: cellSize * 0.3)
                }
            }
        }
        .frame(width: cellSize, height: cellSize)
        .overlay(alignment: .topLeading) {
            if showsCoordinates, c == (flipped ? 7 : 0) { coordinate("\(8 - r)", isLight, cellSize) }
        }
        .overlay(alignment: .bottomTrailing) {
            if showsCoordinates, r == (flipped ? 0 : 7) { coordinate(String(sq.name.prefix(1)), isLight, cellSize) }
        }

        if decorative {
            square
        } else {
            square
                .contentShape(Rectangle())
                .onTapGesture { onTap(sq) }
                .accessibilityElement()
                .accessibilityLabel(spokenSquare(sq))
                .accessibilityValue(isSelected ? loc.t("a11ySelected") : (target == nil ? "" : loc.t(target!.capture ? "a11yCapture" : "a11yTarget")))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onTap(sq) }
                .accessibilityIdentifier("sq-\(sq.name)")
        }
    }

    private var showsCoordinates: Bool { settings.showCoordinates && !decorative }

    private func coordinate(_ text: String, _ isLight: Bool, _ cellSize: CGFloat) -> some View {
        let theme = settings.boardTheme
        return Text(text)
            .font(.system(size: cellSize * 0.2, weight: .bold, design: .rounded))
            .foregroundColor(isLight ? theme.dark : theme.light)
            .padding(.horizontal, cellSize * 0.06)
            .padding(.vertical, cellSize * 0.03)
    }

    private func spokenSquare(_ square: Square) -> String {
        guard let piece = pieces.first(where: { $0.square == square }) else { return "\(square.name), \(loc.t("a11yEmpty"))" }
        return "\(square.name), \(spokenPiece(piece.type, piece.color, loc.language))"
    }
}
