import Foundation
import Combine

/// A position to solve: one the player got wrong in a real game, or one of the built-in starters.
struct Exercise: Codable, Identifiable, Equatable {
    var id: String { moves }
    /// The game up to the critical moment, as `CoachStore.encode` writes it.
    let moves: String
    /// "f3g5", with the promotion piece appended when there is one.
    let best: String
    /// The move played in the game; nil for the starters.
    let played: String?
    let theme: CoachTheme?
    var due: Date
    /// Times solved in a row at the first attempt.
    var streak = 0

    /// Solved once more after the longest wait.
    var isMastered: Bool { streak > TrainingStore.intervals.count }
}

/// Turns the Coach's findings into exercises and brings each one back at growing intervals, so a
/// mistake is revisited just as it starts to fade. Everything stays on the device.
final class TrainingStore: ObservableObject {
    static let shared = TrainingStore()
    /// Days until an exercise returns after the 1st, 2nd, 3rd and 4th correct answer in a row.
    static let intervals = [1, 3, 7, 21]
    private static let key = "xadrez-training"
    private static let limit = 120
    private static let perGame = 5

    @Published private(set) var exercises: [Exercise] = []
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key), let saved = try? JSONDecoder().decode([Exercise].self, from: data) {
            exercises = saved
        } else {
            exercises = Self.starters
        }
    }

    func due(at now: Date = Date()) -> [Exercise] {
        exercises.filter { !$0.isMastered && $0.due <= now }
            // The player's own mistakes come before the starters.
            .sorted { ($0.played == nil ? 1 : 0, $0.due) < ($1.played == nil ? 1 : 0, $1.due) }
    }

    var mastered: Int { exercises.filter(\.isMastered).count }

    /// When the next exercise comes back, if none is waiting now.
    var nextDue: Date? { exercises.filter { !$0.isMastered }.map(\.due).min() }

    /// Adds the player's worst moments of a reviewed game. Exercises already known keep their progress.
    func add(from report: CoachReport, records: [MoveRecord], playerColor: PieceColor?, now: Date = Date()) {
        let mistakes = report.moves
            .filter { (playerColor == nil || $0.record.color == playerColor) && $0.quality >= .mistake && $0.bestFrom != nil && $0.bestTo != nil }
            .sorted { $0.quality == $1.quality ? $0.id < $1.id : $0.quality > $1.quality }
            .prefix(Self.perGame)
        var changed = false
        for move in mistakes {
            guard let from = move.bestFrom, let to = move.bestTo else { continue }
            let prefix = CoachStore.encode(Array(records.prefix(move.id)))
            guard !exercises.contains(where: { $0.moves == prefix }) else { continue }
            exercises.append(Exercise(moves: prefix, best: from.name + to.name + (move.bestPromotion?.rawValue ?? ""),
                                      played: CoachStore.encode([move.record]), theme: move.theme, due: now))
            changed = true
        }
        guard changed else { return }
        while exercises.count > Self.limit {
            exercises.remove(at: exercises.firstIndex(where: \.isMastered) ?? 0)
        }
        save()
    }

    /// Records the outcome of an exercise. Only a first-try answer counts towards mastering it.
    func record(_ exercise: Exercise, solvedAtFirstTry: Bool, now: Date = Date()) {
        guard let index = exercises.firstIndex(where: { $0.id == exercise.id }) else { return }
        let days: Int
        if solvedAtFirstTry {
            days = Self.intervals[min(exercises[index].streak, Self.intervals.count - 1)]
            exercises[index].streak += 1
        } else {
            days = 1
            exercises[index].streak = 0
        }
        // Due from the start of that day, so it doesn't depend on the hour it was solved.
        let calendar = Calendar.current
        exercises[index].due = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: now)) ?? now
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(exercises) { defaults.set(data, forKey: Self.key) }
    }

    /// Classic traps, so there is something to solve before the first reviewed game.
    static let starters: [Exercise] = [
        starter("e2e4,e7e5,g1f3,d8g5", "f3g5", .missedCapture),
        starter("e2e4,e7e5,f1c4,b8c6,d1h5,g8f6", "h5f7", .missedMate),
        starter("f2f3,e7e5,g2g4", "d8h4", .missedMate),
        starter("e2e4,c7c5,d2d4,c5d4,g1f3,e7e5,f3e5", "d8a5", .missedFork),
        starter("e2e4,c7c6,d2d4,d7d5,b1c3,d5e4,c3e4,b8d7,d1e2,g8f6", "e4d6", .missedMate),
        starter("e2e4,e7e5,g1f3,d7d6,f1c4,c8g4,b1c3,g7g6,f3e5,g4d1,c4f7,e8e7", "c3d5", .missedMate),
    ]

    private static func starter(_ moves: String, _ best: String, _ theme: CoachTheme) -> Exercise {
        Exercise(moves: moves, best: best, played: nil, theme: theme, due: .distantPast)
    }
}
