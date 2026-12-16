import XCTest
@testable import iXadrez

/// FEN reader shared by the tests.
func game(fen: String) -> ChessGame {
    let parts = fen.split(separator: " ").map(String.init)
    var board: Board = Array(repeating: Array(repeating: nil, count: 8), count: 8)
    for (r, row) in parts[0].split(separator: "/").enumerated() {
        var c = 0
        for ch in row {
            if let n = ch.wholeNumberValue { c += n; continue }
            board[r][c] = Piece(type: PieceType(rawValue: ch.lowercased())!, color: ch.isUppercase ? .white : .black)
            c += 1
        }
    }
    let g = ChessGame()
    g.board = board
    g.turn = parts[1] == "w" ? .white : .black
    g.castling = CastlingRights(wK: parts[2].contains("K"), wQ: parts[2].contains("Q"), bK: parts[2].contains("k"), bQ: parts[2].contains("q"))
    g.enPassant = parts[3] == "-" ? nil : square(parts[3])
    g.positionCounts = [:]
    return g
}

func square(_ s: String) -> Square {
    let chars = Array(s)
    return Square(r: 8 - chars[1].wholeNumberValue!, c: Array("abcdefgh").firstIndex(of: chars[0])!)
}

final class SearchBoardTests: XCTestCase {
    private func perft(_ board: SearchBoard, _ depth: Int) -> Int {
        var nodes = 0
        for move in board.pseudoMoves() {
            let before = (board.squares, board.hash, board.castling, board.enPassant, board.halfmoves)
            guard board.make(move) else { continue }
            nodes += depth == 1 ? 1 : perft(board, depth - 1)
            board.unmake()
            XCTAssertTrue(before == (board.squares, board.hash, board.castling, board.enPassant, board.halfmoves), "unmake must restore the board")
        }
        return nodes
    }

    func testPerftMatchesPublishedCounts() {
        for (fen, counts) in [
            ("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", [20, 400, 8902]),
            ("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", [48, 2039, 97862]),
            ("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", [14, 191, 2812, 43238]),
            ("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", [6, 264, 9467]),
            ("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", [44, 1486, 62379]),
        ] {
            for (i, expected) in counts.enumerated() {
                XCTAssertEqual(perft(SearchBoard(game(fen: fen)), i + 1), expected, "perft \(i + 1) \(fen)")
            }
        }
    }

    /// Random games: the incremental hash must match one computed from scratch, and both engines
    /// must agree on every legal move.
    func testAgreesWithTheRulesEngineInRandomGames() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<6 {
            let g = ChessGame()
            let fast = SearchBoard(g)
            for _ in 0..<80 {
                let legal = g.allLegalMoves()
                guard let move = legal.randomElement(using: &generator) else { break }
                let quick = fast.pseudoMoves().filter { m in
                    guard fast.make(m) else { return false }
                    fast.unmake()
                    return true
                }
                XCTAssertEqual(quick.count, legal.count)
                let next = quick.first { $0.from == move.from.r * 8 + move.from.c && $0.to == move.to.r * 8 + move.to.c
                    && $0.promotion == (move.promotion.map(FastPiece.code) ?? 0) }!
                XCTAssertTrue(fast.make(next))
                g.makeMove(from: move.from, to: move.to, promotion: move.promotion)
                let rebuilt = SearchBoard(g)
                XCTAssertEqual(fast.hash, rebuilt.hash)
                XCTAssertEqual(fast.hashes, rebuilt.hashes)
            }
        }
    }
}

final class BotTests: XCTestCase {
    func testFindsMateInTwo() {
        // Two rooks ladder: 1.Rb7 and 2.Ra8#.
        let g = game(fen: "7k/8/R7/1R6/8/8/8/K7 w - - 0 1")
        let result = ChessAI.analyse(game: g)
        XCTAssertTrue(ChessAI.isMateScore(result.score))
        XCTAssertGreaterThan(result.score, 0)
    }

    func testDoesNotThrowAwayAWinByStalemate() {
        let g = game(fen: "k7/8/1K6/8/8/8/8/2Q5 w - - 0 1")
        for level in [BotDifficulty.medium, .hard, .master] {
            let move = ChessAI.pickMove(game: g, difficulty: level)!
            g.clone().makeMove(from: move.from, to: move.to).map { XCTAssertNotEqual($0.status, "stalemate", "\(level)") }
        }
    }

    func testMasterMatesWithKingAndRook() {
        let g = game(fen: "8/8/8/3k4/8/8/8/R3K3 w - - 0 1")
        var plies = 0
        while !g.isGameOver, plies < 100 {
            let best = ChessAI.analyse(game: g, depth: 8, nodeLimit: 40_000).best!
            g.makeMove(from: best.from, to: best.to, promotion: best.promotion)
            plies += 1
        }
        XCTAssertEqual(g.result, .checkmate, "after \(plies) plies")
    }

    func testEveryLevelAlwaysPlaysALegalMove() {
        for level in BotDifficulty.allCases where level != .master {
            let g = ChessGame()
            for _ in 0..<12 {
                guard let move = ChessAI.pickMove(game: g, difficulty: level) else { return XCTFail("no move for \(level)") }
                XCTAssertNotNil(g.makeMove(from: move.from, to: move.to, promotion: move.promotion))
            }
        }
    }

    /// Repeating a position once isn't a draw: a player a queen up who shuffles a rook is still winning.
    func testSecondOccurrenceIsNotScoredAsADraw() {
        let records = CoachStore.decode("e2e4,e7e5,g1f3,d8g5,f3g5,h7h6,g5f3,a7a6,h1g1,a8a7,g1h1,a7a8,h1g1")
        let last = ChessCoach.review(records).moves.last!
        XCTAssertGreaterThan(last.evalAfter, 600)
        XCTAssertLessThan(last.quality, .mistake)
    }

    /// Off the main thread, like the app does: on a real device the system kills an app that blocks it.
    func testReviewIsRepeatable() async {
        let records = CoachStore.decode("e2e4,e7e5,g1f3,d8g5,a2a3,g5d2,c1d2,b8c6")
        let (a, b) = await Task.detached { (ChessCoach.review(records), ChessCoach.review(records)) }.value
        XCTAssertEqual(a.moves.map(\.evalAfter), b.moves.map(\.evalAfter))
        XCTAssertEqual(a.moves.map(\.quality), b.moves.map(\.quality))
    }
}

final class OpeningBookTests: XCTestCase {
    func testEveryLineIsLegalAndNamed() {
        for line in OpeningBook.lines {
            let records = CoachStore.decode(line.moves.joined(separator: ","))
            XCTAssertEqual(records.count, line.moves.count, line.en)
            XCTAssertLessThanOrEqual(line.named, line.moves.count, line.en)
            XCTAssertEqual(OpeningBook.opening(of: records)?.en, line.en)
        }
    }

    func testNames() {
        XCTAssertNil(OpeningBook.opening(of: CoachStore.decode("e2e4,e7e5")))
        XCTAssertEqual(OpeningBook.opening(of: CoachStore.decode("e2e4,c7c5"))?.pt, "Defesa Siciliana")
        XCTAssertEqual(OpeningBook.opening(of: CoachStore.decode("e2e4,e7e5,g1f3,b8c6,f1b5,h7h6"))?.pt, "Abertura Espanhola")
    }

    func testBookOnlyAnswersKnownPositions() {
        XCTAssertNotNil(OpeningBook.move(for: ChessGame()))
        XCTAssertNil(OpeningBook.move(for: game(fen: "4k3/8/8/8/8/8/8/R3K3 w - - 0 1")))
        let g = ChessGame()
        g.makeMove(from: square("a2"), to: square("a4"))
        XCTAssertNil(OpeningBook.move(for: g))
    }
}
