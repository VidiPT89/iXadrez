import UIKit

/// Short taps that follow the moves. iOS ignores them on devices without a Taptic Engine and when
/// the user turned system haptics off; the app has its own switch in Settings too.
enum Haptics {
    private static var on: Bool { AppSettings.shared.hapticsOn }

    static func select() { if on { UISelectionFeedbackGenerator().selectionChanged() } }
    static func move() { if on { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
    static func capture() { if on { UIImpactFeedbackGenerator(style: .medium).impactOccurred() } }
    static func success() { if on { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    static func warning() { if on { UINotificationFeedbackGenerator().notificationOccurred(.warning) } }
}
