import Foundation

/// Time control for a 1 vs 1 game on the same device.
enum ClockSetting: String, Codable, CaseIterable {
    case none, five, ten, fifteen

    var seconds: TimeInterval {
        switch self {
        case .none: return 0
        case .five: return 300
        case .ten: return 600
        case .fifteen: return 900
        }
    }

    /// Seconds added after each move.
    var increment: TimeInterval { self == .fifteen ? 10 : 0 }

    var label: String {
        switch self {
        case .none: return "∞"
        case .five: return "5 min"
        case .ten: return "10 min"
        case .fifteen: return "15 min + 10 s"
        }
    }
}

/// The unfinished local game, kept so closing the app never loses it.
struct SavedGame: Codable, Equatable {
    let moves: String
    let isBot: Bool
    let level: BotDifficulty
    let playerColor: String
    let clock: ClockSetting
    let whiteTime: TimeInterval
    let blackTime: TimeInterval

    private static let key = "xadrez-saved-game"

    static func load() -> SavedGame? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(SavedGame.self, from: $0) }
    }

    func store() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
