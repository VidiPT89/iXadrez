import SwiftUI

/// A short shower of colored paper for a win. Drawn once and gone; nothing at all with Reduce Motion.
struct ConfettiView: View {
    private struct Piece {
        let x: Double, delay: Double, speed: Double, spin: Double, sway: Double, size: Double, color: Int
    }

    // State, so a redraw of the screen behind doesn't start the shower again.
    @State private var pieces: [Piece] = (0..<70).map { _ in
        Piece(x: .random(in: 0...1), delay: .random(in: 0...0.9), speed: .random(in: 0.35...0.75), spin: .random(in: 2...7),
              sway: .random(in: 0.01...0.05), size: .random(in: 6...11), color: .random(in: 0..<4))
    }
    private let colors: [Color] = [Theme.cyan, Theme.violet, Theme.gold, Theme.good]
    @State private var start = Date()
    @State private var done = false
    private let duration = 3.2

    var body: some View {
        if UIAccessibility.isReduceMotionEnabled || done {
            EmptyView()
        } else {
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let t = timeline.date.timeIntervalSince(start)
                    guard t < duration else { return }
                    for piece in pieces {
                        let local = t - piece.delay
                        guard local > 0 else { continue }
                        let x = (piece.x + sin(local * 3 + piece.spin) * piece.sway) * size.width
                        let y = -20 + local * piece.speed * size.height
                        var layer = context
                        layer.translateBy(x: x, y: y)
                        layer.rotate(by: .radians(local * piece.spin))
                        layer.opacity = min(1, (duration - t) * 1.5)
                        layer.fill(Path(CGRect(x: -piece.size / 2, y: -piece.size / 4, width: piece.size, height: piece.size / 2)),
                                   with: .color(colors[piece.color]))
                    }
                }
            }
            .task {
                try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
                done = true
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
