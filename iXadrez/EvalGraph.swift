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
                Path { p in
                    p.move(to: CGPoint(x: 0, y: size.height / 2))
                    p.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                }
                .stroke(Theme.panelBorder, lineWidth: 1)

                Path { p in
                    p.move(to: CGPoint(x: 0, y: size.height / 2))
                    for i in moves.indices { p.addLine(to: point(i, size)) }
                }
                .stroke(Theme.gold, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                if moves.indices.contains(ply) {
                    let here = point(ply, size)
                    Path { p in
                        p.move(to: CGPoint(x: here.x, y: 0))
                        p.addLine(to: CGPoint(x: here.x, y: size.height))
                    }
                    .stroke(Theme.inkDim, lineWidth: 1)
                }

                ForEach(moves.filter { $0.quality >= .mistake || $0.id == ply }) { move in
                    Circle()
                        .fill(move.quality >= .mistake ? CoachView.color(move.quality) : Theme.gold)
                        .frame(width: 8, height: 8)
                        .padding(2)
                        .background(Circle().fill(Theme.panel))
                        .position(point(move.id, size))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                let i = Int((value.location.x / max(1, size.width) * Double(moves.count)).rounded()) - 1
                ply = min(moves.count - 1, max(0, i))
            })
        }
        .frame(height: 96)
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
                y: size.height * (1 - height(moves[i].evalAfter)))
    }
}
