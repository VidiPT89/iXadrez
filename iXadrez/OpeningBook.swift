import Foundation

/// A small opening repertoire: it gives the bot variety and lets the Coach name the opening.
enum OpeningBook {
    struct Line {
        let pt: String
        let en: String
        /// Plies after which the game can be called by this name.
        let named: Int
        let moves: [String]

        init(_ pt: String, _ en: String, _ named: Int, _ moves: String) {
            self.named = named
            self.pt = pt
            self.en = en
            self.moves = moves.split(separator: " ").map(String.init)
        }

        func name(_ lang: AppLanguage) -> String { lang == .pt ? pt : en }
    }

    static let lines: [Line] = [
        Line("Abertura Italiana", "Italian Game", 5, "e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3 g8f6 d2d3 d7d6"),
        Line("Defesa dos Dois Cavalos", "Two Knights Defence", 6, "e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 d2d3 f8e7"),
        Line("Abertura Espanhola", "Ruy Lopez", 5, "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 f1e1 b7b5 a4b3 d7d6"),
        Line("Espanhola, Defesa Berlinense", "Ruy Lopez, Berlin Defence", 6, "e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1 f6e4"),
        Line("Abertura Escocesa", "Scotch Game", 5, "e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 f3d4 g8f6 b1c3 f8b4"),
        Line("Defesa Petrov", "Petrov Defence", 4, "e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4 d2d4 d6d5"),
        Line("Abertura dos Quatro Cavalos", "Four Knights Game", 6, "e2e4 e7e5 g1f3 b8c6 b1c3 g8f6 f1b5 f8b4"),
        Line("Siciliana, Variante Najdorf", "Sicilian, Najdorf Variation", 10, "e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 f1e2 e7e5"),
        Line("Siciliana, Variante do Dragão", "Sicilian, Dragon Variation", 10, "e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 g7g6 f1e2 f8g7"),
        Line("Siciliana Aberta", "Open Sicilian", 5, "e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g8f6 b1c3 d7d6"),
        Line("Defesa Siciliana", "Sicilian Defence", 2, "e2e4 c7c5"),
        Line("Defesa Francesa", "French Defence", 2, "e2e4 e7e6 d2d4 d7d5 b1c3 g8f6 e4e5 f6d7 f2f4 c7c5"),
        Line("Francesa, Variante do Avanço", "French, Advance Variation", 5, "e2e4 e7e6 d2d4 d7d5 e4e5 c7c5 c2c3 b8c6 g1f3"),
        Line("Defesa Caro-Kann", "Caro-Kann Defence", 2, "e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 c8f5 e4g3 f5g6"),
        Line("Defesa Escandinava", "Scandinavian Defence", 2, "e2e4 d7d5 e4d5 d8d5 b1c3 d5a5 d2d4 g8f6"),
        Line("Gambito de Dama Recusado", "Queen's Gambit Declined", 4, "d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5 f8e7 e2e3 e8g8"),
        Line("Gambito de Dama Aceite", "Queen's Gambit Accepted", 4, "d2d4 d7d5 c2c4 d5c4 g1f3 g8f6 e2e3 e7e6 f1c4"),
        Line("Defesa Eslava", "Slav Defence", 4, "d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 d5c4 a2a4 c8f5"),
        Line("Sistema Londres", "London System", 5, "d2d4 d7d5 g1f3 g8f6 c1f4 e7e6 e2e3 f8d6"),
        Line("Defesa Índia do Rei", "King's Indian Defence", 6, "d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 g1f3 e8g8 f1e2 e7e5"),
        Line("Defesa Nimzo-Índia", "Nimzo-Indian Defence", 6, "d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3 e8g8"),
        Line("Abertura Inglesa", "English Opening", 1, "c2c4 e7e5 b1c3 g8f6 g1f3 b8c6"),
        Line("Abertura Réti", "Réti Opening", 3, "g1f3 d7d5 c2c4 e7e6 g2g3 g8f6 f1g2"),
        Line("Gambito de Dama", "Queen's Gambit", 3, "d2d4 d7d5 c2c4"),
    ]

    /// A random book move for the position, or nil once the game has left the book.
    static func move(for game: ChessGame) -> Move? {
        let played = tokens(game.history)
        // A custom starting position has no history but isn't the start of a game either.
        guard played.count == (game.fullmoveNumber - 1) * 2 + (game.turn == .black ? 1 : 0),
              !played.isEmpty || game.board == initialBoard() else { return nil }
        let next = lines.filter { $0.moves.count > played.count && Array($0.moves.prefix(played.count)) == played }
            .map { $0.moves[played.count] }
        guard let token = next.randomElement() else { return nil }
        return game.allLegalMoves(for: game.turn).first { $0.from.name + $0.to.name == token }
    }

    /// How many of the game's first plies follow a known line.
    static func depth(of records: [MoveRecord]) -> Int {
        let played = tokens(records)
        return lines.map { commonPrefix($0.moves, played) }.max() ?? 0
    }

    /// The most specific opening the game has reached.
    static func opening(of records: [MoveRecord]) -> Line? {
        let played = tokens(records)
        return lines.filter { commonPrefix($0.moves, played) >= $0.named }.max { $0.named < $1.named }
    }

    private static func tokens(_ records: [MoveRecord]) -> [String] {
        records.map { $0.from.name + $0.to.name }
    }

    private static func commonPrefix(_ a: [String], _ b: [String]) -> Int {
        zip(a, b).prefix { $0 == $1 }.count
    }
}
