import SwiftUI

/// The evaluation over the whole game: above the line White is better, below it Black is. Touch or
/// drag to jump to a move; the explanation card shows its exact value.
struct EvalGraph: View {
    @ObservedObject var loc = Loc.shared
    let moves: [CoachMoveReview]
    @Binding var ply: Int

    /// Win probability keeps a lost queen from flattening everything else on the graph.
    private func height(_ centipawns: Int) -> Double { 1 / (1 + exp(-0.00368208 * Double(centipawns))) }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                // White's share of the game, filled from the bottom up to the line.
                Path { p in
                    p.move(to: CGPoint(x: 0, y: size.height))
                    p.addLine(to: CGPoint(x: 0, y: size.height / 2))
                    for i in moves.indices { p.addLine(to: point(i, size)) }
                    p.addLine(to: CGPoint(x: size.width, y: size.height))
                    p.closeSubpath()
                }
                .fill(Theme.inkFaint.opacity(0.2))

                Path { p in
                    p.move(to: CGPoint(x: 0, y: size.height / 2))
                    p.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                }
                .stroke(Theme.inkFaint.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                Path { p in
                    p.move(to: CGPoint(x: 0, y: size.height / 2))
                    for i in moves.indices { p.addLine(to: point(i, size)) }
                }
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

                if moves.indices.contains(ply) {
                    let here = point(ply, size)
                    Path { p in
                        p.move(to: CGPoint(x: here.x, y: 0))
                        p.addLine(to: CGPoint(x: here.x, y: size.height))
                    }
                    .stroke(Theme.ink.opacity(0.45), lineWidth: 1)
                }

                ForEach(moves.filter { $0.quality >= .mistake || $0.id == ply }) { move in
                    Circle()
                        .fill(move.quality >= .mistake ? CoachView.color(move.quality) : Theme.ink)
                        .frame(width: 9, height: 9)
                        .padding(2)
                        .background(Circle().fill(Theme.surface))
                        .position(point(move.id, size))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                let i = Int((value.location.x / max(1, size.width) * Double(moves.count)).rounded()) - 1
                ply = min(moves.count - 1, max(0, i))
            })
        }
        .frame(height: 104)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bg.opacity(0.6)))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel(loc.t("coachGraph"))
        .accessibilityValue(moves.indices.contains(ply) ? "\(sanText(moves[ply].record.san, loc.language)), \(String(format: "%+.1f", Double(moves[ply].evalAfter) / 100))" : "")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: ply = min(moves.count - 1, ply + 1)
            case .decrement: ply = max(0, ply - 1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("eval-graph")
    }

    private func point(_ i: Int, _ size: CGSize) -> CGPoint {
        CGPoint(x: size.width * Double(i + 1) / Double(max(1, moves.count)),
                y: size.height * (0.06 + 0.88 * (1 - height(moves[i].evalAfter))))
    }
}
