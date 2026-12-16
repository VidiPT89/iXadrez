import UIKit

/// Short taps that follow the moves. iOS ignores them on devices without a Taptic Engine and when
/// the user turned system haptics off.
enum Haptics {
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    static func move() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func capture() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}
