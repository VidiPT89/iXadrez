import Foundation

/// Reads and writes games in PGN, the text format every chess site and app understands.
enum PGN {
    static func export(_ records: [MoveRecord], white: String, black: String, date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy.MM.dd"
        let result = result(of: records)
        let tags = [("Event", "iXadrez"), ("Site", "https://ividi.dev"), ("Date", formatter.string(from: date)), ("Round", "-"),
                    ("White", white), ("Black", black), ("Result", result)]
        let header = tags.map { "[\($0.0) \"\($0.1.replacingOccurrences(of: "\"", with: "'"))\"]" }.joined(separator: "\n")

        var words: [String] = []
        for (i, record) in records.enumerated() {
            if i % 2 == 0 { words.append("\(i / 2 + 1).") }
            words.append(record.san)
        }
        words.append(result)
        // The standard asks for lines under 80 characters.
        var lines = [""]
        for word in words {
            if lines[lines.count - 1].count + word.count + 1 > 79 { lines.append("") }
            lines[lines.count - 1] += (lines[lines.count - 1].isEmpty ? "" : " ") + word
        }
        return header + "\n\n" + lines.joined(separator: "\n") + "\n"
    }

    private static func result(of records: [MoveRecord]) -> String {
        switch records.last?.status {
        case "checkmate": return records.last?.color == .white ? "1-0" : "0-1"
        case "stalemate", "draw": return "1/2-1/2"
        default: return "*"
        }
    }

    enum ImportError: Error, Equatable {
        case empty, customStart
        /// The move that couldn't be played, as written.
        case badMove(String)
    }

    /// The main line of the first game in `text`. Comments, variations and annotations are skipped.
    static func parse(_ text: String) throws -> [MoveRecord] {
        var movetext = ""
        var started = false
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            // "{[%clk 0:10:00]}" comments may wrap onto a line of their own; only tags look like [Name "…"].
            if trimmed.range(of: #"^\[\w+\s+""#, options: .regularExpression) != nil {
                if started { break } // the next game's tags
                if trimmed.hasPrefix("[FEN ") { throw ImportError.customStart }
                continue
            }
            if trimmed.hasPrefix("%") { continue }
            if !trimmed.isEmpty { started = true }
            movetext += trimmed + "\n"
        }

        let game = ChessGame()
        for token in tokens(movetext) {
            if ["1-0", "0-1", "1/2-1/2", "½-½", "*"].contains(token) { break }
            // Other sites may play on after a third repetition nobody claimed; here the game ends there.
            if game.isGameOver { break }
            guard let move = find(token, in: game) else { throw ImportError.badMove(token) }
            game.makeMove(from: move.from, to: move.to, promotion: move.promotion)
        }
        guard !game.history.isEmpty else { throw ImportError.empty }
        return game.history
    }

    private static func tokens(_ movetext: String) -> [String] {
        var clean = ""
        var variation = 0
        var inComment = false, inLineComment = false
        for ch in movetext {
            if inComment { if ch == "}" { inComment = false }; continue }
            if inLineComment { if ch == "\n" { inLineComment = false }; continue }
            switch ch {
            case "{": inComment = true; clean += " "
            case ";": inLineComment = true; clean += " "
            case "(": variation += 1; clean += " "
            case ")": variation = max(0, variation - 1)
            default: if variation == 0 { clean.append(ch) }
            }
        }
        return clean.split(whereSeparator: \.isWhitespace).compactMap { word in
            // "12.", "12...", "12.Nf3" → the move, if any.
            let token = word.replacingOccurrences(of: #"^\d+\.+"#, with: "", options: .regularExpression)
            if token.isEmpty || token.hasPrefix("$") || Int(token) != nil || token.allSatisfy({ ".!?".contains($0) }) { return nil }
            return token
        }
    }

    private static func find(_ token: String, in game: ChessGame) -> Move? {
        let san = token.replacingOccurrences(of: #"[+#!?]+$"#, with: "", options: .regularExpression)
        let legal = game.allLegalMoves(for: game.turn)
        switch san.replacingOccurrences(of: "0", with: "O") {
        case "O-O": return legal.first { $0.castle == "K" }
        case "O-O-O": return legal.first { $0.castle == "Q" }
        default: break
        }
        let pattern = #"^([KQRBN]?)([a-h]?)([1-8]?)[x:]?([a-h])([1-8])(?:=?([QRBN]))?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: san, range: NSRange(san.startIndex..., in: san)) else { return nil }
        func group(_ i: Int) -> String {
            Range(match.range(at: i), in: san).map { String(san[$0]) } ?? ""
        }
        let type = group(1).isEmpty ? PieceType.pawn : PieceType(rawValue: group(1).lowercased())
        let promotion = group(6).isEmpty ? nil : PieceType(rawValue: group(6).lowercased())
        let found = legal.filter { move in
            move.piece.type == type && move.to.name == group(4) + group(5) && move.promotion == promotion && move.castle == nil
                && (group(2).isEmpty || move.from.name.hasPrefix(group(2)))
                && (group(3).isEmpty || move.from.name.hasSuffix(group(3)))
        }
        return found.count == 1 ? found[0] : nil
    }
}
