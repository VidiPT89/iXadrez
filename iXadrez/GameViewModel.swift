import Foundation
import Combine
import SwiftUI
import UIKit

enum GameMode {
    case oneVOne, bot, multiplayer
}

@MainActor
final class GameViewModel: ObservableObject {
    @Published private(set) var game = ChessGame()
    @Published private(set) var pieces: [PieceInstance] = []
    @Published var selected: Square? = nil
    @Published private(set) var legalTargets: [Move] = []
    @Published var flipped: Bool = false
    @Published private(set) var lastMove: (from: Square, to: Square)? = nil
    @Published var mode: GameMode = .oneVOne
    @Published var botLevel: BotDifficulty = .medium
    @Published private(set) var thinking: Bool = false
    /// The side the person plays against the bot.
    @Published private(set) var playerColor: PieceColor = .white
    /// What the hint button revealed: the piece to move first, then its destination.
    @Published private(set) var hint: (from: Square, to: Square?)? = nil
    @Published private(set) var hintLoading = false
    @Published private(set) var clock: ClockSetting = .none
    @Published private(set) var whiteTime: TimeInterval = 0
    @Published private(set) var blackTime: TimeInterval = 0
    /// The side that ran out of time, if any.
    @Published private(set) var flagged: PieceColor? = nil
    @Published var promotionCandidates: [Move]? = nil
    @Published var showResult: Bool = false
    @Published private(set) var canRedo: Bool = false
    /// My assigned color in multiplayer mode; nil for local modes. Gates whose turn it is to tap.
    @Published var networkColor: PieceColor? = nil
    /// Set when the opponent resigns (or I do) — e.g. "resign-w". The engine can't detect this
    /// on its own since it's not a rules outcome, so it's surfaced as separate state.
    @Published var multiplayerResult: String? = nil

    /// Fires after a genuinely local move (mode == .multiplayer only) so a wrapper view model
    /// can broadcast it — never fires for moves applied via applyRemoteMove or the bot.
    var onLocalMove: ((MoveRecord) -> Void)? = nil

    private var requestToken = UUID()
    private var redoStack: [[MoveRecord]] = []
    private var hintMove: Move? = nil
    private var clockTimer: Timer? = nil
    /// The game screen is showing; a bot reply that lands after it left must not set the clock going.
    private var clockOnScreen = false
    /// The result of this game already went into the player's record.
    private var resultClaimed = false
    private var lastTick = Date()
    /// Whether the game on the board is the one in the saved slot.
    private var ownsSavedGame = false

    private var botColor: PieceColor { playerColor.opponent }

    /// Over by the rules, or on time.
    var isOver: Bool { game.isGameOver || flagged != nil }

    func newGame(mode: GameMode, level: BotDifficulty = .medium, playerColor: PieceColor = .white,
                 clock: ClockSetting = .none, networkColor: PieceColor? = nil) {
        setUp(mode: mode, level: level, playerColor: playerColor, clock: clock, networkColor: networkColor)
        startIfBotMovesFirst()
    }

    private func setUp(mode: GameMode, level: BotDifficulty, playerColor: PieceColor, clock: ClockSetting, networkColor: PieceColor?) {
        self.mode = mode
        self.botLevel = level
        self.networkColor = networkColor
        self.playerColor = playerColor
        self.clock = clock
        whiteTime = clock.seconds
        blackTime = clock.seconds
        flagged = nil
        ownsSavedGame = false
        resultClaimed = false
        animateNextMove = true
        haltClock()
        clearHint()
        self.multiplayerResult = nil
        onLocalMove = nil
        requestToken = UUID()
        game = ChessGame()
        flipped = networkColor == .black || (mode == .bot && playerColor == .black)
        pieces = PieceInstance.fresh(from: game.board)
        selected = nil
        legalTargets = []
        lastMove = nil
        thinking = false
        promotionCandidates = nil
        showResult = false
        redoStack = []
        canRedo = false
    }

    /// Starts a local game from the position reached after `records` — used by the Coach's
    /// "retry this moment" so a player can try the critical position again.
    func newGame(from records: [MoveRecord], mode: GameMode, level: BotDifficulty, playerColor: PieceColor = .white) {
        setUp(mode: mode, level: level, playerColor: playerColor, clock: .none, networkColor: nil)
        replay(records)
        saveGame()
        startIfBotMovesFirst()
    }

    private func replay(_ records: [MoveRecord]) {
        for record in records {
            game.makeMove(from: record.from, to: record.to, promotion: record.promotion)
        }
        pieces = PieceInstance.fresh(from: game.board)
        markLastMove()
    }

    private func startIfBotMovesFirst() {
        if mode == .bot, game.turn == botColor, !isOver { requestBotMove() }
    }

    private func markLastMove() {
        lastMove = game.history.last.map { ($0.from, $0.to) }
    }

    // MARK: Saving

    func resume(_ saved: SavedGame) {
        setUp(mode: saved.isBot ? .bot : .oneVOne, level: saved.level,
              playerColor: PieceColor(rawValue: saved.playerColor) ?? .white, clock: saved.clock, networkColor: nil)
        replay(CoachStore.decode(saved.moves))
        whiteTime = saved.whiteTime
        blackTime = saved.blackTime
        ownsSavedGame = true
        faceMover()
        startIfBotMovesFirst()
    }

    /// Keeps the local game on disk after every change; a finished or untouched one is not worth resuming.
    func saveGame() {
        guard mode != .multiplayer else { return }
        guard !isOver, !game.history.isEmpty else {
            // Opening a new board and leaving without a move must not erase the previous game.
            if ownsSavedGame || isOver { SavedGame.clear() }
            ownsSavedGame = false
            return
        }
        ownsSavedGame = true
        SavedGame(moves: CoachStore.encode(game.history), isBot: mode == .bot, level: botLevel, playerColor: playerColor.rawValue,
                  clock: clock, whiteTime: whiteTime, blackTime: blackTime).store()
    }

    // MARK: Clock

    /// Runs while the game screen is visible, from White's first move on.
    func startClock() {
        clockOnScreen = true
        runClock()
    }

    func stopClock() {
        clockOnScreen = false
        haltClock()
    }

    private func runClock() {
        guard clockOnScreen, clock != .none, clockTimer == nil, !isOver, !game.history.isEmpty else { return }
        lastTick = Date()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // The default mode pauses while the page scrolls, which would stop the clock.
        RunLoop.main.add(timer, forMode: .common)
        clockTimer = timer
    }

    private func haltClock() {
        clockTimer?.invalidate()
        clockTimer = nil
    }

    private func tick(now: Date = Date()) {
        let elapsed = now.timeIntervalSince(lastTick)
        lastTick = now
        spend(elapsed)
    }

    func spend(_ elapsed: TimeInterval) {
        guard clock != .none, !isOver else { return }
        if game.turn == .white { whiteTime = max(0, whiteTime - elapsed) } else { blackTime = max(0, blackTime - elapsed) }
        let left = game.turn == .white ? whiteTime : blackTime
        // Once a second, so even a crash can't give time back.
        if Int(left) != Int(left + elapsed) { saveGame() }
        guard left <= 0 else { return }
        flagged = game.turn
        haltClock()
        selected = nil
        legalTargets = []
        promotionCandidates = nil
        SoundEngine.shared.playEnd()
        Haptics.warning()
        saveGame()
        showResult = true
    }

    // MARK: Hint

    /// First tap shows which piece to move; the second, where to.
    func requestHint() {
        guard mode == .bot, !thinking, !hintLoading, !isOver, game.turn == playerColor else { return }
        if let hintMove {
            hint = (hintMove.from, hintMove.to)
            return
        }
        hintLoading = true
        let token = requestToken
        let ply = game.history.count
        let snapshot = game.clone()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let best = ChessAI.analyse(game: snapshot, timeBudget: 2).best
            DispatchQueue.main.async {
                guard let self, self.requestToken == token, self.game.history.count == ply else { return }
                self.hintLoading = false
                guard let best else { return }
                self.hintMove = best
                self.hint = (best.from, nil)
                self.selected = nil
                self.legalTargets = []
            }
        }
    }

    private func clearHint() {
        hint = nil
        hintMove = nil
        hintLoading = false
    }

    // MARK: Moves

    var statusText: (over: Bool, key: String, winner: PieceColor?) {
        if let flagged {
            // Without enough material to ever mate, the side still on the clock only gets a draw.
            let canMate = game.canPossiblyMate(flagged.opponent)
            return (true, canMate ? "timeout" : "timeoutDraw", canMate ? flagged.opponent : nil)
        }
        let s = game.gameStatusText()
        return (s.over, s.key, s.winner)
    }

    func tapSquare(_ square: Square) {
        guard !thinking, !isOver else { return }
        if mode == .multiplayer, let myColor = networkColor, game.turn != myColor { return }
        if selected != nil {
            let candidates = legalTargets.filter { $0.to == square }
            if !candidates.isEmpty {
                attemptMove(candidates)
                return
            }
        }
        if let piece = game.pieceAt(square.r, square.c), piece.color == game.turn {
            selected = square
            legalTargets = game.legalMoves(from: square)
            SoundEngine.shared.playClick()
        } else {
            selected = nil
            legalTargets = []
        }
    }

    /// True for the pieces that can be picked up and dragged right now.
    func canDrag(_ piece: PieceInstance) -> Bool {
        !thinking && !isOver && piece.color == game.turn && (mode != .multiplayer || networkColor == game.turn)
    }

    func beginDrag(from square: Square) {
        guard selected != square, let piece = game.pieceAt(square.r, square.c), piece.color == game.turn else { return }
        selected = square
        legalTargets = game.legalMoves(from: square)
        Haptics.select()
    }

    /// Drops the dragged piece; an illegal square just sends it back.
    func endDrag(from: Square, to: Square) {
        guard !thinking, !isOver, selected == from else { return }
        let candidates = legalTargets.filter { $0.to == to }
        if candidates.isEmpty {
            if to != from { selected = nil; legalTargets = [] }
            return
        }
        animateNextMove = candidates.count > 1
        attemptMove(candidates)
    }

    /// A dragged piece is already where it belongs, so it must not slide there again.
    private var animateNextMove = true

    private func attemptMove(_ candidates: [Move]) {
        if candidates.count > 1 {
            promotionCandidates = candidates
            return
        }
        finalize(candidates[0])
    }

    func choosePromotion(_ type: PieceType) {
        guard let candidates = promotionCandidates else { return }
        let chosen = candidates.first { $0.promotion == type } ?? candidates[0]
        promotionCandidates = nil
        finalize(chosen)
    }

    private func finalize(_ move: Move, isLocal: Bool = true) {
        let animateThis = animateNextMove
        animateNextMove = true
        // A move the bot was still thinking about when a flag fell arrives too late.
        if flagged != nil { return }
        // Charge the time since the last tick to whoever is moving; the flag may fall right here.
        if clockTimer != nil {
            tick()
            if isOver { return }
        }
        let wasCapture = move.capture
        guard let record = game.makeMove(from: move.from, to: move.to, promotion: move.promotion) else { return }
        selected = nil
        legalTargets = []
        lastMove = (move.from, move.to)
        redoStack = []
        canRedo = false
        clearHint()

        let animate = animateThis && !UIAccessibility.isReduceMotionEnabled
        withAnimation(animate ? .spring(response: 0.32, dampingFraction: 0.86) : nil) {
            applyMoveToPieces(move)
        }
        if clock != .none {
            if record.color == .white { whiteTime += clock.increment } else { blackTime += clock.increment }
            runClock()
        }
        saveGame()
        if game.isGameOver { Haptics.success() } else if record.status == "check" { Haptics.warning() } else if wasCapture { Haptics.capture() } else { Haptics.move() }
        turnBoardToMover()
        announce(record)

        if record.status == "check" { SoundEngine.shared.playCheck() }
        else if game.isGameOver { SoundEngine.shared.playEnd() }
        else if wasCapture { SoundEngine.shared.playCapture() }
        else { SoundEngine.shared.playMove() }

        // Broadcast before the game-over check, or a mating move would never reach the opponent.
        if isLocal, mode == .multiplayer {
            onLocalMove?(record)
        }
        if game.isGameOver {
            stopClock()
            showResult = true
            return
        }
        startIfBotMovesFirst()
    }

    /// On a shared device the board can follow the turn, once the move has finished sliding.
    /// After a take-back or when a game comes back from disk there is no move to wait for.
    private func faceMover() {
        guard mode == .oneVOne, AppSettings.shared.autoFlip else { return }
        flipped = game.turn == .black
    }

    /// True once per game: a mate taken back and given again is still one result.
    func claimResult() -> Bool {
        defer { resultClaimed = true }
        return !resultClaimed
    }

    func clearSelection() {
        selected = nil
        legalTargets = []
    }

    private func turnBoardToMover() {
        guard mode == .oneVOne, AppSettings.shared.autoFlip, !game.isGameOver else { return }
        let token = requestToken
        let ply = game.history.count
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.requestToken == token, self.game.history.count == ply else { return }
            self.flipped = self.game.turn == .black
        }
    }

    /// Reads the other side's moves aloud for VoiceOver users, who can't see the piece slide.
    private func announce(_ record: MoveRecord) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: spokenMove(record, Loc.shared.language))
    }

    /// Applies an opponent's move that arrived over the network. Looks the move up via
    /// legalMoves so castle/en-passant metadata is populated correctly for the piece-list
    /// animation, then reuses the exact same apply path as a local move.
    func applyRemoteMove(from: Square, to: Square, promotion: PieceType?) {
        let candidates = game.legalMoves(from: from).filter { $0.to == to && $0.promotion == promotion }
        guard let move = candidates.first ?? game.legalMoves(from: from).first(where: { $0.to == to }) else { return }
        finalize(move, isLocal: false)
    }

    /// Updates the piece-instance list in place, preserving identity so SwiftUI slides the
    /// moved piece(s) from their old square to the new one instead of popping in/out.
    private func applyMoveToPieces(_ move: Move) {
        var updated = pieces

        if move.enPassant {
            let capR = move.piece.color == .white ? move.to.r + 1 : move.to.r - 1
            updated.removeAll { $0.square == Square(r: capR, c: move.to.c) }
        } else if move.capture {
            updated.removeAll { $0.square == move.to }
        }

        if let idx = updated.firstIndex(where: { $0.square == move.from }) {
            updated[idx].square = move.to
            if let promo = move.promotion { updated[idx].type = promo }
        }

        if let castle = move.castle {
            let rank = move.from.r
            let rookFromC = castle == "K" ? 7 : 0
            let rookToC = castle == "K" ? 5 : 3
            if let rIdx = updated.firstIndex(where: { $0.square == Square(r: rank, c: rookFromC) }) {
                updated[rIdx].square = Square(r: rank, c: rookToC)
            }
        }

        pieces = updated
    }

    /// So the bot always feels like it "thought" for a moment, even at Beginner/Easy where
    /// the search itself finishes almost instantly.
    private nonisolated static let botMinDelay: TimeInterval = 0.55

    private func requestBotMove() {
        thinking = true
        let token = requestToken
        let snapshot = game.clone()
        let level = botLevel
        let startedAt = Date()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let move = ChessAI.pickMove(game: snapshot, difficulty: level)
            let elapsed = Date().timeIntervalSince(startedAt)
            let wait = max(0, Self.botMinDelay - elapsed)
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                guard let self, self.requestToken == token else { return }
                self.thinking = false
                if let move {
                    self.finalize(move)
                }
            }
        }
    }

    /// Plies to take back so it's the player's turn again: their move and the bot's reply, or just
    /// their own when it ended the game. On a shared device, one move at a time.
    private var undoCount: Int { mode == .bot && game.turn == playerColor ? 2 : 1 }

    /// Only in untimed local games: a clock can't give back the time spent.
    var canTakeBack: Bool { mode != .multiplayer && clock == .none }

    var canUndo: Bool { canTakeBack && !thinking && game.history.count >= undoCount }

    func undoLastTurn() {
        guard canUndo else { return }
        let removeCount = undoCount
        redoStack.append(Array(game.history.suffix(removeCount)))
        canRedo = true
        requestToken = UUID()
        game.undoPlies(removeCount)
        pieces = PieceInstance.fresh(from: game.board)
        selected = nil
        legalTargets = []
        clearHint()
        markLastMove()
        showResult = false
        faceMover()
        saveGame()
        SoundEngine.shared.playClick()
    }

    func redoLastTurn() {
        guard canTakeBack, !thinking, let batch = redoStack.popLast() else { return }
        for record in batch {
            game.makeMove(from: record.from, to: record.to, promotion: record.promotion)
        }
        canRedo = !redoStack.isEmpty
        pieces = PieceInstance.fresh(from: game.board)
        selected = nil
        legalTargets = []
        clearHint()
        markLastMove()
        faceMover()
        saveGame()
        SoundEngine.shared.playClick()
    }

    func flipBoard() { flipped.toggle() }

    func isKingInCheckSquare() -> Square? {
        game.isInCheck(game.turn) ? game.findKing(game.turn) : nil
    }
}
