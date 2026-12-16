import Foundation

/// Compact move used only inside the search.
struct FastMove: Equatable {
    let from: Int
    let to: Int
    var promotion: Int = 0 // 0 or one of FastPiece.knight…queen
    var enPassant = false
    var castle = false
}

enum FastPiece {
    static let pawn = 1, knight = 2, bishop = 3, rook = 4, queen = 5, king = 6

    static func code(_ type: PieceType) -> Int {
        switch type {
        case .pawn: return pawn
        case .knight: return knight
        case .bishop: return bishop
        case .rook: return rook
        case .queen: return queen
        case .king: return king
        }
    }

    static func type(_ code: Int) -> PieceType {
        [.pawn, .pawn, .knight, .bishop, .rook, .queen, .king][code]
    }
}

/// Geometry tables shared by every search board. Squares are numbered row * 8 + column, with
/// row 0 at Black's back rank, exactly like `Square`.
private enum Geometry {
    static let knight = steps([(-2, -1), (-2, 1), (-1, -2), (-1, 2), (1, -2), (1, 2), (2, -1), (2, 1)])
    static let king = steps([(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)])
    /// Diagonals first (0–3), then straight lines (4–7).
    static let rays: [[[Int]]] = (0..<64).map { sq in
        [(-1, -1), (-1, 1), (1, -1), (1, 1), (-1, 0), (1, 0), (0, -1), (0, 1)].map { dr, dc in
            var result: [Int] = []
            var r = sq / 8 + dr, c = sq % 8 + dc
            while (0..<8).contains(r), (0..<8).contains(c) {
                result.append(r * 8 + c)
                r += dr; c += dc
            }
            return result
        }
    }
    /// Castling rights that survive a move touching the square (bits: 1 wK, 2 wQ, 4 bK, 8 bQ).
    static let castleMask: [Int] = (0..<64).map { sq in
        switch sq {
        case 0: return 15 & ~8
        case 4: return 15 & ~12
        case 7: return 15 & ~4
        case 56: return 15 & ~2
        case 60: return 15 & ~3
        case 63: return 15 & ~1
        default: return 15
        }
    }

    private static func steps(_ offsets: [(Int, Int)]) -> [[Int]] {
        (0..<64).map { sq in
            offsets.compactMap { dr, dc in
                let r = sq / 8 + dr, c = sq % 8 + dc
                return (0..<8).contains(r) && (0..<8).contains(c) ? r * 8 + c : nil
            }
        }
    }
}

private enum Zobrist {
    /// Fixed seed, so searches are repeatable.
    private static let keys: [UInt64] = {
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        return (0..<(13 * 64 + 16 + 64 + 1)).map { _ in
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }()
    static func table() -> [UInt64] { keys }
    static let castling = 13 * 64
    static let enPassant = 13 * 64 + 16
    static let side = 13 * 64 + 16 + 64
}

/// A make/unmake board built for speed. `ChessGame` stays the source of truth for the rules; this
/// one exists so the bot and the Coach can look several moves deeper in the same time. The tests
/// compare both, move tree by move tree.
final class SearchBoard {
    /// Positive for White, negative for Black, zero when empty.
    private(set) var squares: [Int]
    private(set) var whiteToMove: Bool
    private(set) var castling: Int
    private(set) var enPassant: Int // square index or -1
    private(set) var halfmoves: Int
    private(set) var hash: UInt64 = 0
    /// Hashes of every position reached so far, the current one last.
    private(set) var hashes: [UInt64] = []
    /// Where the real game ends and the search begins in `hashes`.
    private var rootIndex = 0
    private var whiteKing = 60
    private var blackKing = 4

    private struct Undo {
        let move: FastMove
        let captured: Int
        let castling: Int
        let enPassant: Int
        let halfmoves: Int
        let hash: UInt64
        let moved: Int
    }
    private var undos: [Undo] = []

    private let keys = Zobrist.table()
    private let knightSteps = Geometry.knight
    private let kingSteps = Geometry.king
    private let rays = Geometry.rays
    private let castleMask = Geometry.castleMask

    init(_ game: ChessGame) {
        squares = [Int](repeating: 0, count: 64)
        for r in 0..<8 {
            for c in 0..<8 {
                guard let p = game.board[r][c] else { continue }
                let code = FastPiece.code(p.type)
                squares[r * 8 + c] = p.color == .white ? code : -code
                if p.type == .king {
                    if p.color == .white { whiteKing = r * 8 + c } else { blackKing = r * 8 + c }
                }
            }
        }
        whiteToMove = game.turn == .white
        castling = (game.castling.wK ? 1 : 0) | (game.castling.wQ ? 2 : 0) | (game.castling.bK ? 4 : 0) | (game.castling.bQ ? 8 : 0)
        enPassant = game.enPassant.map { $0.r * 8 + $0.c } ?? -1
        halfmoves = game.halfmoveClock
        hash = fullHash()
        hashes = [hash]
        seedRepetitions(from: game)
    }

    /// Replays the game so positions that already happened count as repetitions in the search.
    private func seedRepetitions(from game: ChessGame) {
        guard !game.history.isEmpty else { return }
        let replay = SearchBoard(ChessGame())
        for record in game.history {
            let from = record.from.r * 8 + record.from.c, to = record.to.r * 8 + record.to.c
            let promotion = record.promotion.map(FastPiece.code) ?? 0
            guard let move = replay.pseudoMoves().first(where: { $0.from == from && $0.to == to && $0.promotion == promotion }),
                  replay.make(move) else { return }
        }
        // A game set up from a custom position doesn't replay to the same place: ignore its history.
        if replay.hash == hash {
            hashes = replay.hashes
            rootIndex = hashes.count - 1
        }
    }

    private func fullHash() -> UInt64 {
        var h: UInt64 = 0
        for sq in 0..<64 where squares[sq] != 0 { h ^= pieceKey(squares[sq], sq) }
        h ^= keys[Zobrist.castling + castling]
        if enPassant >= 0, enPassantUsable(enPassant, byWhite: whiteToMove) { h ^= keys[Zobrist.enPassant + enPassant] }
        if whiteToMove { h ^= keys[Zobrist.side] }
        return h
    }

    private func pieceKey(_ piece: Int, _ sq: Int) -> UInt64 { keys[(piece + 6) * 64 + sq] }

    /// An en passant square only tells positions apart when a pawn can actually capture on it.
    private func enPassantUsable(_ ep: Int, byWhite: Bool) -> Bool {
        let row = byWhite ? ep / 8 + 1 : ep / 8 - 1, col = ep % 8
        let pawn = byWhite ? FastPiece.pawn : -FastPiece.pawn
        return (col > 0 && squares[row * 8 + col - 1] == pawn) || (col < 7 && squares[row * 8 + col + 1] == pawn)
    }

    // MARK: Attacks

    func isAttacked(_ sq: Int, byWhite: Bool) -> Bool {
        let sign = byWhite ? 1 : -1
        for s in knightSteps[sq] where squares[s] == sign * FastPiece.knight { return true }
        for s in kingSteps[sq] where squares[s] == sign * FastPiece.king { return true }
        let row = sq / 8 + sign, col = sq % 8
        if row >= 0, row < 8 {
            if col > 0, squares[row * 8 + col - 1] == sign * FastPiece.pawn { return true }
            if col < 7, squares[row * 8 + col + 1] == sign * FastPiece.pawn { return true }
        }
        for direction in 0..<8 {
            let slider = direction < 4 ? FastPiece.bishop : FastPiece.rook
            for s in rays[sq][direction] {
                let p = squares[s]
                if p == 0 { continue }
                if p == sign * slider || p == sign * FastPiece.queen { return true }
                break
            }
        }
        return false
    }

    var inCheck: Bool { isAttacked(whiteToMove ? whiteKing : blackKing, byWhite: !whiteToMove) }

    // MARK: Move generation

    /// Every move that follows the piece's movement; `make` rejects those that leave the king in check.
    func pseudoMoves(capturesOnly: Bool = false) -> [FastMove] {
        var moves: [FastMove] = []
        moves.reserveCapacity(48)
        let sign = whiteToMove ? 1 : -1
        for from in 0..<64 {
            let piece = squares[from] * sign
            guard piece > 0 else { continue }
            switch piece {
            case FastPiece.pawn:
                pawnMoves(from, sign, capturesOnly, &moves)
            case FastPiece.knight:
                for to in knightSteps[from] { addStep(from, to, sign, capturesOnly, &moves) }
            case FastPiece.king:
                for to in kingSteps[from] { addStep(from, to, sign, capturesOnly, &moves) }
                if !capturesOnly { castlingMoves(from, &moves) }
            default:
                let directions = piece == FastPiece.bishop ? 0..<4 : (piece == FastPiece.rook ? 4..<8 : 0..<8)
                for direction in directions {
                    for to in rays[from][direction] {
                        let target = squares[to]
                        if target == 0 {
                            if !capturesOnly { moves.append(FastMove(from: from, to: to)) }
                            continue
                        }
                        if target * sign < 0 { moves.append(FastMove(from: from, to: to)) }
                        break
                    }
                }
            }
        }
        return moves
    }

    private func addStep(_ from: Int, _ to: Int, _ sign: Int, _ capturesOnly: Bool, _ moves: inout [FastMove]) {
        let target = squares[to] * sign
        if target < 0 || (target == 0 && !capturesOnly) { moves.append(FastMove(from: from, to: to)) }
    }

    private func pawnMoves(_ from: Int, _ sign: Int, _ capturesOnly: Bool, _ moves: inout [FastMove]) {
        let row = from / 8, col = from % 8
        let promotes = row - sign == (sign > 0 ? 0 : 7)
        let ahead = from - 8 * sign
        guard (0..<64).contains(ahead) else { return }

        func add(_ to: Int, enPassant: Bool = false) {
            if promotes {
                for promo in [FastPiece.queen, FastPiece.rook, FastPiece.bishop, FastPiece.knight] {
                    moves.append(FastMove(from: from, to: to, promotion: promo))
                }
            } else {
                moves.append(FastMove(from: from, to: to, enPassant: enPassant))
            }
        }

        if squares[ahead] == 0, !capturesOnly || promotes {
            add(ahead)
            let two = from - 16 * sign
            if !capturesOnly, row == (sign > 0 ? 6 : 1), squares[two] == 0 { moves.append(FastMove(from: from, to: two)) }
        }
        for step in [-1, 1] where (0..<8).contains(col + step) {
            let to = ahead + step
            if squares[to] * sign < 0 { add(to) } else if to == enPassant, squares[to] == 0 { add(to, enPassant: true) }
        }
    }

    private func castlingMoves(_ from: Int, _ moves: inout [FastMove]) {
        let home = whiteToMove ? 60 : 4
        let rook = whiteToMove ? FastPiece.rook : -FastPiece.rook
        let kingSide = castling & (whiteToMove ? 1 : 4) != 0, queenSide = castling & (whiteToMove ? 2 : 8) != 0
        guard from == home, kingSide || queenSide, !inCheck else { return }
        if kingSide, squares[home + 1] == 0, squares[home + 2] == 0, squares[home + 3] == rook,
           !isAttacked(home + 1, byWhite: !whiteToMove) {
            moves.append(FastMove(from: home, to: home + 2, castle: true))
        }
        if queenSide, squares[home - 1] == 0, squares[home - 2] == 0, squares[home - 3] == 0, squares[home - 4] == rook,
           !isAttacked(home - 1, byWhite: !whiteToMove) {
            moves.append(FastMove(from: home, to: home - 2, castle: true))
        }
    }

    func isCapture(_ move: FastMove) -> Bool { squares[move.to] != 0 || move.enPassant }

    // MARK: Make / unmake

    /// Plays the move and returns true, or leaves the board untouched and returns false if it is illegal.
    func make(_ move: FastMove) -> Bool {
        let piece = squares[move.from]
        let sign = piece > 0 ? 1 : -1
        let captureSquare = move.enPassant ? move.to + 8 * sign : move.to
        let captured = squares[captureSquare]
        undos.append(Undo(move: move, captured: captured, castling: castling, enPassant: enPassant,
                          halfmoves: halfmoves, hash: hash, moved: piece))

        if enPassant >= 0, enPassantUsable(enPassant, byWhite: whiteToMove) { hash ^= keys[Zobrist.enPassant + enPassant] }
        if captured != 0 {
            squares[captureSquare] = 0
            hash ^= pieceKey(captured, captureSquare)
        }
        let placed = move.promotion != 0 ? sign * move.promotion : piece
        squares[move.from] = 0
        squares[move.to] = placed
        hash ^= pieceKey(piece, move.from) ^ pieceKey(placed, move.to)
        if piece == FastPiece.king { whiteKing = move.to } else if piece == -FastPiece.king { blackKing = move.to }
        if move.castle {
            let (rookFrom, rookTo) = move.to > move.from ? (move.to + 1, move.to - 1) : (move.to - 2, move.to + 1)
            let rook = squares[rookFrom]
            squares[rookFrom] = 0
            squares[rookTo] = rook
            hash ^= pieceKey(rook, rookFrom) ^ pieceKey(rook, rookTo)
        }
        hash ^= keys[Zobrist.castling + castling]
        castling &= castleMask[move.from] & castleMask[move.to]
        hash ^= keys[Zobrist.castling + castling]

        let isPawn = abs(piece) == FastPiece.pawn
        halfmoves = isPawn || captured != 0 ? 0 : halfmoves + 1
        enPassant = isPawn && abs(move.to - move.from) == 16 ? (move.from + move.to) / 2 : -1
        whiteToMove.toggle()
        hash ^= keys[Zobrist.side]
        if enPassant >= 0, enPassantUsable(enPassant, byWhite: whiteToMove) { hash ^= keys[Zobrist.enPassant + enPassant] }
        hashes.append(hash)

        if isAttacked(sign > 0 ? whiteKing : blackKing, byWhite: sign < 0) {
            unmake()
            return false
        }
        return true
    }

    func unmake() {
        let undo = undos.removeLast()
        hashes.removeLast()
        let move = undo.move
        let sign = undo.moved > 0 ? 1 : -1
        whiteToMove.toggle()
        squares[move.from] = undo.moved
        squares[move.to] = 0
        if undo.captured != 0 { squares[move.enPassant ? move.to + 8 * sign : move.to] = undo.captured }
        if undo.moved == FastPiece.king { whiteKing = move.from } else if undo.moved == -FastPiece.king { blackKing = move.from }
        if move.castle {
            let (rookFrom, rookTo) = move.to > move.from ? (move.to + 1, move.to - 1) : (move.to - 2, move.to + 1)
            squares[rookFrom] = squares[rookTo]
            squares[rookTo] = 0
        }
        castling = undo.castling
        enPassant = undo.enPassant
        halfmoves = undo.halfmoves
        hash = undo.hash
    }

    /// Passes the turn, for null-move pruning. Undo with `unmakeNull`.
    func makeNull() -> (hash: UInt64, enPassant: Int) {
        let saved = (hash, enPassant)
        if enPassant >= 0, enPassantUsable(enPassant, byWhite: whiteToMove) { hash ^= keys[Zobrist.enPassant + enPassant] }
        enPassant = -1
        whiteToMove.toggle()
        hash ^= keys[Zobrist.side]
        hashes.append(hash)
        return saved
    }

    func unmakeNull(_ saved: (hash: UInt64, enPassant: Int)) {
        hashes.removeLast()
        whiteToMove.toggle()
        (hash, enPassant) = saved
    }

    // MARK: Draws

    /// True if 50 moves went by or the position repeats: once within the search is enough, since a side
    /// that can repeat can do it again, but positions from the real game must reach the third time.
    var isRepetitionOrFifty: Bool {
        if halfmoves >= 100 { return true }
        var i = hashes.count - 3
        let oldest = max(0, hashes.count - 1 - halfmoves)
        var earlier = 0
        while i >= oldest {
            if hashes[i] == hash {
                earlier += 1
                if i >= rootIndex || earlier == 2 { return true }
            }
            i -= 2
        }
        return false
    }

    var isBareDraw: Bool {
        var minors = 0
        for piece in squares where piece != 0 {
            switch abs(piece) {
            case FastPiece.king: continue
            case FastPiece.knight, FastPiece.bishop: minors += 1
            default: return false
            }
            if minors > 1 { return false }
        }
        return true
    }
}
