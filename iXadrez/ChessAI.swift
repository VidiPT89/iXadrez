import Foundation

enum BotDifficulty: String, CaseIterable, Codable {
    case beginner, easy, medium, hard, master
}

private struct LevelConfig {
    var depth: Int
    /// The bot picks at random among moves this close to the best one, so games vary.
    var margin: Int
    var blunderChance: Double
    var quiescence: Bool
    var timeBudget: TimeInterval
    var book: Bool
}

private let levels: [BotDifficulty: LevelConfig] = [
    .beginner: LevelConfig(depth: 1, margin: 150, blunderChance: 0.35, quiescence: false, timeBudget: 0.4, book: false),
    .easy: LevelConfig(depth: 2, margin: 60, blunderChance: 0.12, quiescence: false, timeBudget: 0.7, book: false),
    .medium: LevelConfig(depth: 3, margin: 60, blunderChance: 0, quiescence: true, timeBudget: 1.5, book: true),
    .hard: LevelConfig(depth: 4, margin: 40, blunderChance: 0, quiescence: true, timeBudget: 2.0, book: true),
    .master: LevelConfig(depth: 40, margin: 0, blunderChance: 0, quiescence: true, timeBudget: 2.5, book: true),
]

private let mateScore = 1_000_000
private let infinity = 10_000_000

private let pst: [PieceType: [[Int]]] = [
    .pawn: [
        [0, 0, 0, 0, 0, 0, 0, 0],
        [50, 50, 50, 50, 50, 50, 50, 50],
        [10, 10, 20, 30, 30, 20, 10, 10],
        [5, 5, 10, 25, 25, 10, 5, 5],
        [0, 0, 0, 20, 20, 0, 0, 0],
        [5, -5, -10, 0, 0, -10, -5, 5],
        [5, 10, 10, -20, -20, 10, 10, 5],
        [0, 0, 0, 0, 0, 0, 0, 0],
    ],
    .knight: [
        [-50, -40, -30, -30, -30, -30, -40, -50],
        [-40, -20, 0, 0, 0, 0, -20, -40],
        [-30, 0, 10, 15, 15, 10, 0, -30],
        [-30, 5, 15, 20, 20, 15, 5, -30],
        [-30, 0, 15, 20, 20, 15, 0, -30],
        [-30, 5, 10, 15, 15, 10, 5, -30],
        [-40, -20, 0, 5, 5, 0, -20, -40],
        [-50, -40, -30, -30, -30, -30, -40, -50],
    ],
    .bishop: [
        [-20, -10, -10, -10, -10, -10, -10, -20],
        [-10, 0, 0, 0, 0, 0, 0, -10],
        [-10, 0, 5, 10, 10, 5, 0, -10],
        [-10, 5, 5, 10, 10, 5, 5, -10],
        [-10, 0, 10, 10, 10, 10, 0, -10],
        [-10, 10, 10, 10, 10, 10, 10, -10],
        [-10, 5, 0, 0, 0, 0, 5, -10],
        [-20, -10, -10, -10, -10, -10, -10, -20],
    ],
    .rook: [
        [0, 0, 0, 0, 0, 0, 0, 0],
        [5, 10, 10, 10, 10, 10, 10, 5],
        [-5, 0, 0, 0, 0, 0, 0, -5],
        [-5, 0, 0, 0, 0, 0, 0, -5],
        [-5, 0, 0, 0, 0, 0, 0, -5],
        [-5, 0, 0, 0, 0, 0, 0, -5],
        [-5, 0, 0, 0, 0, 0, 0, -5],
        [0, 0, 0, 5, 5, 0, 0, 0],
    ],
    .queen: [
        [-20, -10, -10, -5, -5, -10, -10, -20],
        [-10, 0, 0, 0, 0, 0, 0, -10],
        [-10, 0, 5, 5, 5, 5, 0, -10],
        [-5, 0, 5, 5, 5, 5, 0, -5],
        [0, 0, 5, 5, 5, 5, 0, -5],
        [-10, 5, 5, 5, 5, 5, 0, -10],
        [-10, 0, 5, 0, 0, 0, 0, -10],
        [-20, -10, -10, -5, -5, -10, -10, -20],
    ],
    .king: [
        [-30, -40, -40, -50, -50, -40, -40, -30],
        [-30, -40, -40, -50, -50, -40, -40, -30],
        [-30, -40, -40, -50, -50, -40, -40, -30],
        [-30, -40, -40, -50, -50, -40, -40, -30],
        [-20, -30, -30, -40, -40, -30, -30, -20],
        [-10, -20, -20, -20, -20, -20, -20, -10],
        [20, 20, 0, 0, 0, 0, 20, 20],
        [20, 30, 10, 0, 0, 10, 30, 20],
    ],
]

/// The king belongs in the corner while queens are on, and in the centre once they are gone.
private let kingEndgame: [Int] = [
    -50, -40, -30, -20, -20, -30, -40, -50,
    -30, -20, -10, 0, 0, -10, -20, -30,
    -30, -10, 20, 30, 30, 20, -10, -30,
    -30, -10, 30, 40, 40, 30, -10, -30,
    -30, -10, 30, 40, 40, 30, -10, -30,
    -30, -10, 20, 30, 30, 20, -10, -30,
    -30, -30, 0, 0, 0, 0, -30, -30,
    -50, -30, -30, -30, -30, -30, -30, -50,
]

/// pieceSquare[code][square] from White's side: material plus placement.
private let pieceSquare: [[Int]] = [[Int](repeating: 0, count: 64)]
    + [PieceType.pawn, .knight, .bishop, .rook, .queen, .king].map { type in
        pst[type]!.flatMap { $0 }.map { $0 + (type == .king ? 0 : type.value) }
    }
private let phaseWeight = [0, 0, 1, 1, 2, 4, 0]
private let passedBonus = [0, 120, 70, 40, 20, 10, 5, 0] // by row, as White sees it

/// One search over one position. Not thread safe: create one per thread.
private final class Searcher {
    private struct Entry {
        var hash: UInt64 = 0
        var score: Int32 = 0
        var depth: Int8 = -1
        var bound: UInt8 = 0 // 0 exact, 1 lower, 2 upper
        var from: UInt8 = 0
        var to: UInt8 = 0
        var promotion: UInt8 = 0
    }

    let board: SearchBoard
    private let useQuiescence: Bool
    private let deadline: Date
    private var nodeLimit: Int
    private(set) var stopped = false
    private var nodes = 0
    private var table: [Entry]
    private let tableMask: UInt64
    private var killers = [[FastMove?]](repeating: [nil, nil], count: 128)
    private var history = [Int](repeating: 0, count: 64 * 64)
    private let squareValue = pieceSquare

    init(game: ChessGame, quiescence: Bool, deadline: Date, nodeLimit: Int = .max, tableBits: Int = 16) {
        board = SearchBoard(game)
        useQuiescence = quiescence
        self.deadline = deadline
        self.nodeLimit = nodeLimit
        table = [Entry](repeating: Entry(), count: 1 << tableBits)
        tableMask = UInt64((1 << tableBits) - 1)
    }

    func liftNodeLimit() {
        nodeLimit = .max
        stopped = false
    }

    // MARK: Evaluation

    /// Centipawns from the side to move's point of view.
    private func evaluate() -> Int {
        var score = 0, phase = 0
        var whiteKing = 0, blackKing = 0
        var whiteMaterial = 0, blackMaterial = 0
        var whiteBishops = 0, blackBishops = 0
        // Most advanced / most backward pawn rows per file, to spot passed pawns.
        var whitePawnRows = [Int](repeating: -1, count: 10), blackPawnRows = [Int](repeating: 8, count: 10)
        var hasPawns = false
        let squares = board.squares
        for sq in 0..<64 {
            let piece = squares[sq]
            if piece == 0 { continue }
            if piece > 0 {
                score += squareValue[piece][sq]
                phase += phaseWeight[piece]
                if piece == FastPiece.king { whiteKing = sq } else { whiteMaterial += 1 }
                if piece == FastPiece.bishop { whiteBishops += 1 }
                if piece == FastPiece.pawn { hasPawns = true; whitePawnRows[sq % 8 + 1] = max(whitePawnRows[sq % 8 + 1], sq / 8) }
            } else {
                score -= squareValue[-piece][sq ^ 56]
                phase += phaseWeight[-piece]
                if piece == -FastPiece.king { blackKing = sq } else { blackMaterial += 1 }
                if piece == -FastPiece.bishop { blackBishops += 1 }
                if piece == -FastPiece.pawn { hasPawns = true; blackPawnRows[sq % 8 + 1] = min(blackPawnRows[sq % 8 + 1], sq / 8) }
            }
        }
        if whiteBishops >= 2 { score += 30 }
        if blackBishops >= 2 { score -= 30 }

        if hasPawns {
            for sq in 8..<56 where abs(squares[sq]) == FastPiece.pawn {
                let row = sq / 8, file = sq % 8 + 1
                if squares[sq] > 0 {
                    if blackPawnRows[file - 1] >= row, blackPawnRows[file] >= row, blackPawnRows[file + 1] >= row { score += passedBonus[row] }
                } else if whitePawnRows[file - 1] <= row, whitePawnRows[file] <= row, whitePawnRows[file + 1] <= row {
                    score -= passedBonus[7 - row]
                }
            }
        }

        // Slide the king from its middlegame square values to the endgame ones.
        let endgame = 24 - min(24, phase)
        let king = squareValue[FastPiece.king]
        score += (kingEndgame[whiteKing] - king[whiteKing]) * endgame / 24
        score -= (kingEndgame[blackKing ^ 56] - king[blackKing ^ 56]) * endgame / 24

        // Against a bare king, drive it to the edge and bring our own king closer.
        if whiteMaterial == 0 || blackMaterial == 0, phase >= 2 {
            let loser = whiteMaterial == 0 ? whiteKing : blackKing
            let row = loser / 8, col = loser % 8
            let edge = max(3 - row, row - 4) + max(3 - col, col - 4)
            let distance = abs(whiteKing / 8 - blackKing / 8) + abs(whiteKing % 8 - blackKing % 8)
            let push = edge * 20 + (14 - distance) * 8
            score += whiteMaterial == 0 ? -push : push
        }
        return board.whiteToMove ? score : -score
    }

    // MARK: Search

    private func shouldStop() -> Bool {
        nodes += 1
        if nodes > nodeLimit || (nodes & 1023 == 0 && Date() > deadline) { stopped = true }
        return stopped
    }

    private func ordered(_ moves: [FastMove], first: FastMove?, ply: Int) -> [FastMove] {
        let killer = killers[min(ply, 127)]
        let scored = moves.map { move -> (FastMove, Int) in
            if let first, first.from == move.from, first.to == move.to, first.promotion == move.promotion { return (move, 1 << 40) }
            let victim = move.enPassant ? FastPiece.pawn : abs(board.squares[move.to])
            if victim != 0 { return (move, 1 << 30 + victim * 100 - abs(board.squares[move.from]) + move.promotion * 50) }
            if move.promotion == FastPiece.queen { return (move, 1 << 30) }
            if killer[0] == move { return (move, 1 << 29) }
            if killer[1] == move { return (move, 1 << 28) }
            return (move, min(history[move.from * 64 + move.to], 1 << 27))
        }
        return scored.sorted { $0.1 > $1.1 }.map(\.0)
    }

    private func quiescence(_ alphaIn: Int, _ beta: Int, ply: Int, depth: Int) -> Int {
        if shouldStop() { return 0 }
        var alpha = alphaIn
        let inCheck = depth > -4 && board.inCheck
        var best = -infinity
        if !inCheck {
            best = evaluate()
            if best >= beta { return best }
            alpha = max(alpha, best)
        }
        var legal = 0
        for move in ordered(board.pseudoMoves(capturesOnly: !inCheck), first: nil, ply: ply) {
            if !inCheck, move.promotion != 0, move.promotion != FastPiece.queen { continue }
            guard board.make(move) else { continue }
            legal += 1
            let score = -quiescence(-beta, -alpha, ply: ply + 1, depth: depth - 1)
            board.unmake()
            if stopped { return 0 }
            if score > best { best = score }
            if score > alpha { alpha = score }
            if alpha >= beta { break }
        }
        return inCheck && legal == 0 ? -mateScore + ply : best
    }

    func search(_ depthIn: Int, _ alphaIn: Int, _ beta: Int, ply: Int, allowNull: Bool = true) -> Int {
        if shouldStop() { return 0 }
        if board.isRepetitionOrFifty {
            // A mate on the hundredth half-move still wins.
            if board.halfmoves >= 100, board.inCheck, !hasLegalMove() { return -mateScore + ply }
            return 0
        }
        if board.isBareDraw { return 0 }

        let inCheck = board.inCheck
        var depth = depthIn
        if inCheck, useQuiescence, ply < 60 { depth += 1 }
        if depth <= 0 {
            if useQuiescence { return quiescence(alphaIn, beta, ply: ply, depth: 0) }
            if !hasLegalMove() { return inCheck ? -mateScore + ply : 0 }
            return evaluate()
        }

        var alpha = alphaIn
        let slot = Int(board.hash & tableMask)
        let entry = table[slot]
        var tableMove: FastMove? = nil
        if entry.depth >= 0, entry.hash == board.hash {
            tableMove = FastMove(from: Int(entry.from), to: Int(entry.to), promotion: Int(entry.promotion))
            if Int(entry.depth) >= depth {
                var score = Int(entry.score)
                if score > mateScore - 1000 { score -= ply } else if score < -mateScore + 1000 { score += ply }
                if entry.bound == 0 || (entry.bound == 1 && score >= beta) || (entry.bound == 2 && score <= alpha) { return score }
            }
        }

        let nullWindow = beta - alpha == 1
        if allowNull, nullWindow, depth >= 3, !inCheck, useQuiescence, hasPieces(), beta < mateScore - 1000, evaluate() >= beta {
            let saved = board.makeNull()
            let score = -search(depth - 3, -beta, -beta + 1, ply: ply + 1, allowNull: false)
            board.unmakeNull(saved)
            if stopped { return 0 }
            if score >= beta { return score > mateScore - 1000 ? beta : score }
        }

        var best = -infinity
        var bestMove: FastMove? = nil
        var legal = 0
        for move in ordered(board.pseudoMoves(), first: tableMove, ply: ply) {
            let quiet = !board.isCapture(move) && move.promotion == 0
            guard board.make(move) else { continue }
            legal += 1
            var score: Int
            if legal == 1 {
                score = -search(depth - 1, -beta, -alpha, ply: ply + 1)
            } else {
                // Late quiet moves are rarely best: look shallower first, and again in full if they surprise.
                let reduction = useQuiescence && depth >= 3 && legal > 4 && quiet && !inCheck && !board.inCheck ? 1 : 0
                score = -search(depth - 1 - reduction, -alpha - 1, -alpha, ply: ply + 1)
                if score > alpha, reduction > 0 { score = -search(depth - 1, -alpha - 1, -alpha, ply: ply + 1) }
                if score > alpha, score < beta { score = -search(depth - 1, -beta, -alpha, ply: ply + 1) }
            }
            board.unmake()
            if stopped { return 0 }
            if score > best { best = score; bestMove = move }
            if score > alpha { alpha = score }
            if alpha >= beta {
                if quiet {
                    let k = min(ply, 127)
                    if killers[k][0] != move { killers[k][1] = killers[k][0]; killers[k][0] = move }
                    history[move.from * 64 + move.to] += depth * depth
                }
                break
            }
        }
        if legal == 0 { return inCheck ? -mateScore + ply : 0 }

        var stored = best
        if stored > mateScore - 1000 { stored += ply } else if stored < -mateScore + 1000 { stored -= ply }
        table[slot] = Entry(hash: board.hash, score: Int32(stored), depth: Int8(min(depth, 100)),
                            bound: best >= beta ? 1 : (best <= alphaIn ? 2 : 0),
                            from: UInt8(bestMove!.from), to: UInt8(bestMove!.to), promotion: UInt8(bestMove!.promotion))
        return best
    }

    private func hasLegalMove() -> Bool {
        for move in board.pseudoMoves() where board.make(move) {
            board.unmake()
            return true
        }
        return false
    }

    /// Null-move pruning is unsound in pawn endings, where being forced to move can lose.
    private func hasPieces() -> Bool {
        let sign = board.whiteToMove ? 1 : -1
        return board.squares.contains { $0 * sign >= FastPiece.knight && $0 * sign <= FastPiece.queen }
    }

    func rootMoves() -> [FastMove] {
        ordered(board.pseudoMoves(), first: nil, ply: 0).filter { move in
            guard board.make(move) else { return false }
            board.unmake()
            return true
        }
    }

    /// Exact score of one root move, searched to `depth`.
    func score(of move: FastMove, depth: Int) -> Int {
        guard board.make(move) else { return -infinity }
        defer { board.unmake() }
        return -search(depth - 1, -infinity, infinity, ply: 1)
    }

    /// Deepens one ply at a time and returns the last depth that finished.
    func best(maxDepth: Int) -> (move: FastMove, score: Int, depth: Int)? {
        var moves = rootMoves()
        guard let fallback = moves.first else { return nil }
        var result = (move: fallback, score: 0, depth: 0)
        for depth in 1...maxDepth {
            var alpha = -infinity
            var bestMove = moves[0]
            for (i, move) in moves.enumerated() {
                guard board.make(move) else { continue }
                var score: Int
                if i == 0 {
                    score = -search(depth - 1, -infinity, infinity, ply: 1)
                } else {
                    score = -search(depth - 1, -alpha - 1, -alpha, ply: 1)
                    if !stopped, score > alpha { score = -search(depth - 1, -infinity, -alpha, ply: 1) }
                }
                board.unmake()
                if stopped { break }
                if score > alpha { alpha = score; bestMove = move }
            }
            // A depth cut short holds unreliable scores: keep the last one that finished.
            if stopped { break }
            result = (bestMove, alpha, depth)
            moves.removeAll { $0 == bestMove }
            moves.insert(bestMove, at: 0)
            if abs(alpha) > mateScore - 1000, mateScore - abs(alpha) <= depth { break }
        }
        return result
    }
}

enum ChessAI {
    struct Analysis {
        var best: Move?
        /// Centipawns from the side to move's point of view.
        var score: Int
        /// Score of the move asked about, from the same search; nil if none was given.
        var played: Int?
    }

    /// The best move and, optionally, the score of the move that was actually played. Both come from
    /// the same depth, since comparing searches of consecutive positions skews by the horizon.
    /// Bounded by depth and nodes (the time budget is only a safety net) so a review is repeatable.
    /// Safe to call from a background thread.
    static func analyse(game: ChessGame, played: (from: Square, to: Square, promotion: PieceType?)? = nil,
                        depth: Int = 6, nodeLimit: Int = 150_000, timeBudget: TimeInterval = 8) -> Analysis {
        if game.isGameOver {
            return Analysis(best: nil, score: game.result == .checkmate ? -mateScore : 0, played: nil)
        }
        let searcher = Searcher(game: game, quiescence: true, deadline: Date().addingTimeInterval(timeBudget), nodeLimit: nodeLimit)
        guard let result = searcher.best(maxDepth: depth) else { return Analysis(best: nil, score: 0, played: nil) }
        var playedScore: Int? = nil
        if let played {
            if same(result.move, played) {
                playedScore = result.score
            } else if let move = searcher.rootMoves().first(where: { same($0, played) }) {
                searcher.liftNodeLimit()
                let score = searcher.score(of: move, depth: max(1, result.depth))
                if !searcher.stopped { playedScore = min(score, result.score) }
            }
        }
        return Analysis(best: legalMove(result.move, in: game), score: result.score, played: playedScore)
    }

    static func isMateScore(_ score: Int) -> Bool { abs(score) > mateScore - 1000 }

    /// Picks a move for the side to move. Safe to call from a background thread.
    static func pickMove(game: ChessGame, difficulty: BotDifficulty) -> Move? {
        let config = levels[difficulty]!
        if config.book, let move = OpeningBook.move(for: game) { return move }
        let legal = game.allLegalMoves(for: game.turn)
        guard legal.count > 1 else { return legal.first }
        if Double.random(in: 0..<1) < config.blunderChance { return legal.randomElement() }

        let searcher = Searcher(game: game, quiescence: config.quiescence, deadline: Date().addingTimeInterval(config.timeBudget),
                                tableBits: difficulty == .master ? 19 : 16)
        if config.margin == 0 {
            return searcher.best(maxDepth: config.depth).flatMap { legalMove($0.move, in: game) }
        }
        var scored: [(move: FastMove, score: Int)] = []
        for depth in 1...config.depth {
            var pass: [(move: FastMove, score: Int)] = []
            for move in searcher.rootMoves() {
                let score = searcher.score(of: move, depth: depth)
                if searcher.stopped { break }
                pass.append((move, score))
            }
            if searcher.stopped, !scored.isEmpty { break }
            scored = pass
            if searcher.stopped { break }
        }
        guard let top = scored.map(\.score).max() else { return legal.randomElement() }
        // Never trade a forced mate for a "close enough" move.
        let margin = isMateScore(top) ? 0 : config.margin
        return scored.filter { top - $0.score <= margin }.randomElement().flatMap { legalMove($0.move, in: game) }
    }

    private static func same(_ move: FastMove, _ other: (from: Square, to: Square, promotion: PieceType?)) -> Bool {
        move.from == other.from.r * 8 + other.from.c && move.to == other.to.r * 8 + other.to.c
            && move.promotion == (other.promotion.map(FastPiece.code) ?? 0)
    }

    private static func legalMove(_ move: FastMove, in game: ChessGame) -> Move? {
        game.legalMoves(from: Square(r: move.from / 8, c: move.from % 8)).first { same(move, ($0.from, $0.to, $0.promotion)) }
    }
}
