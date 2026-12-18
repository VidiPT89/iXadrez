import XCTest
@testable import iXadrez

final class PGNTests: XCTestCase {
    func testRoundTrip() throws {
        let records = CoachStore.decode("e2e4,e7e5,g1f3,b8c6,f1c4,g8f6,e1g1,f8e7")
        let text = PGN.export(records, white: "Ana \"A\"", black: "Rui", date: Date(timeIntervalSince1970: 0))
        XCTAssertTrue(text.contains("[White \"Ana 'A'\"]"))
        XCTAssertTrue(text.contains("4. O-O Be7 *"), text)
        XCTAssertEqual(try PGN.parse(text).map(\.san), records.map(\.san))
    }

    func testReadsGamesFromOtherSites() throws {
        let text = """
        [Event "Live Chess"]
        [Site "Chess.com"]
        [Result "1-0"]

        1. e4 {[%clk 0:09:58]} 1... e5 {[%clk 0:09:57]} 2. Bc4 $1 Nc6 (2... Nf6 3. d3 (3. Nf3 Nxe4) c6) 3. Qh5?! Nf6??
        ; a full line comment
        4. Qxf7# 1-0

        [Event "Another game"]

        1. d4 d5 *
        """
        let records = try PGN.parse(text)
        XCTAssertEqual(records.map(\.san), ["e4", "e5", "Bc4", "Nc6", "Qh5", "Nf6", "Qxf7#"])
    }

    func testDisambiguationPromotionAndWindowsLines() throws {
        let moves = "1. a4 b5 2. axb5 a6 3. bxa6 Nc6 4. a7 Rb8 5. a8=N Nf6\r\n6. Nc3 g6 7. N3b5 *"
        let records = try PGN.parse("[Event \"x\"]\r\n\r\n" + moves)
        XCTAssertEqual(records[8].promotion, .knight)
        XCTAssertEqual(records.last?.from.name, "c3")
    }

    func testStopsAtAnUnclaimedRepetition() throws {
        let records = try PGN.parse("1. Nf3 Nf6 2. Ng1 Ng8 3. Nf3 Nf6 4. Ng1 Ng8 5. e4 e5 *")
        XCTAssertEqual(records.count, 8)
    }

    func testErrors() {
        XCTAssertThrowsError(try PGN.parse("")) { XCTAssertEqual($0 as? PGN.ImportError, .empty) }
        XCTAssertThrowsError(try PGN.parse("1. e4 e5 2. Ke3")) { XCTAssertEqual($0 as? PGN.ImportError, .badMove("Ke3")) }
        XCTAssertThrowsError(try PGN.parse("olá mundo")) { XCTAssertEqual($0 as? PGN.ImportError, .badMove("olá")) }
        XCTAssertThrowsError(try PGN.parse("[FEN \"8/8/8/8/8/8/8/K1k5 w - - 0 1\"]\n\n1. Ka2")) { XCTAssertEqual($0 as? PGN.ImportError, .customStart) }
    }
}

final class TrainingTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "training-tests")
        defaults.removePersistentDomain(forName: "training-tests")
    }

    /// The engine itself must agree with the answer of every built-in exercise.
    func testStartersAreSound() {
        for exercise in TrainingStore.starters {
            let records = CoachStore.decode(exercise.moves)
            XCTAssertEqual(records.count, exercise.moves.split(separator: ",").count, exercise.moves)
            let position = ChessGame()
            records.forEach { position.makeMove(from: $0.from, to: $0.to, promotion: $0.promotion) }
            let best = ChessAI.analyse(game: position).best!
            XCTAssertEqual(best.from.name + best.to.name, exercise.best, exercise.moves)
        }
    }

    func testMistakesBecomeExercisesOnce() {
        let store = TrainingStore(defaults: defaults)
        let before = store.exercises.count
        let records = CoachStore.decode("e2e4,e7e5,g1f3,d8g5,a2a3")
        let report = ChessCoach.review(records)
        store.add(from: report, records: records, playerColor: .white)
        store.add(from: report, records: records, playerColor: .white)
        XCTAssertEqual(store.exercises.count, before) // same position as a starter: not repeated
        store.add(from: report, records: records, playerColor: .black)
        XCTAssertEqual(store.exercises.count, before + 1)
        XCTAssertEqual(store.exercises.last?.played, "d8g5")
        XCTAssertEqual(store.exercises.last?.moves, "e2e4,e7e5,g1f3")
        XCTAssertEqual(store.due().first?.played, "d8g5", "own mistakes come first")
        XCTAssertEqual(TrainingStore(defaults: defaults).exercises, store.exercises, "saved on the device")
    }

    func testSpacedRepetition() {
        let store = TrainingStore(defaults: defaults)
        let id = store.exercises[0].id
        func current() -> Exercise { store.exercises.first { $0.id == id }! }
        var now = Date()
        for days in TrainingStore.intervals {
            XCTAssertTrue(store.due(at: now).contains { $0.id == id })
            store.record(current(), solvedAtFirstTry: true, now: now)
            XCTAssertFalse(store.due(at: now).contains { $0.id == id })
            now = Calendar.current.date(byAdding: .day, value: days, to: now)!
        }
        XCTAssertFalse(current().isMastered, "the 21-day review still has to happen")
        XCTAssertTrue(store.due(at: now).contains { $0.id == id })
        store.record(current(), solvedAtFirstTry: true, now: now)
        XCTAssertTrue(current().isMastered)
        XCTAssertFalse(store.due(at: .distantFuture).contains { $0.id == id })

        let other = store.exercises[1]
        store.record(other, solvedAtFirstTry: true)
        store.record(other, solvedAtFirstTry: false)
        XCTAssertEqual(store.exercises[1].streak, 0)
    }
}

@MainActor
final class GameViewModelTests: XCTestCase {
    override func setUp() async throws { SavedGame.clear() }
    override func tearDown() async throws { SavedGame.clear() }

    private func play(_ vm: GameViewModel, _ from: String, _ to: String) {
        vm.tapSquare(square(from))
        vm.tapSquare(square(to))
    }

    private func waitForBot(_ vm: GameViewModel) async throws {
        for _ in 0..<200 where vm.thinking { try await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertFalse(vm.thinking)
    }

    func testPlayingBlackLetsTheBotStartAndUndoKeepsItsFirstMove() async throws {
        let vm = GameViewModel()
        vm.newGame(mode: .bot, level: .beginner, playerColor: .black)
        XCTAssertTrue(vm.flipped)
        try await waitForBot(vm)
        XCTAssertEqual(vm.game.history.count, 1)
        XCTAssertFalse(vm.canUndo, "nothing of the player's to take back yet")
        play(vm, "a7", "a6")
        try await waitForBot(vm)
        XCTAssertEqual(vm.game.history.count, 3)
        vm.undoLastTurn()
        XCTAssertEqual(vm.game.history.count, 1)
        XCTAssertEqual(vm.game.turn, .black)
        vm.redoLastTurn()
        XCTAssertEqual(vm.game.history.count, 3)
    }

    func testTakingBackOnASharedDeviceGoesOneMoveAtATimeAndNeverWithAClock() async throws {
        let vm = GameViewModel()
        vm.newGame(mode: .oneVOne)
        XCTAssertFalse(vm.canUndo)
        play(vm, "e2", "e4")
        play(vm, "e7", "e5")
        vm.undoLastTurn()
        XCTAssertEqual(vm.game.history.count, 1)
        XCTAssertEqual(vm.game.turn, .black)
        vm.redoLastTurn()
        XCTAssertEqual(vm.game.history.count, 2)
        XCTAssertFalse(vm.canRedo)

        vm.newGame(mode: .oneVOne, clock: .five)
        play(vm, "e2", "e4")
        XCTAssertFalse(vm.canUndo, "the clock can't give back the time spent")
        vm.undoLastTurn()
        XCTAssertEqual(vm.game.history.count, 1)
        vm.stopClock()

        vm.newGame(mode: .multiplayer, networkColor: .white)
        play(vm, "e2", "e4")
        XCTAssertFalse(vm.canUndo)

        // Against the bot the clock runs for both, and a timed game can't be taken back either.
        vm.newGame(mode: .bot, level: .beginner, playerColor: .white, clock: .five)
        play(vm, "e2", "e4")
        try await waitForBot(vm)
        XCTAssertEqual(vm.game.history.count, 2)
        XCTAssertFalse(vm.canUndo)
        vm.spend(400)
        XCTAssertEqual(vm.statusText.key, "timeout")
        XCTAssertEqual(vm.statusText.winner, .black)
        play(vm, "d2", "d4")
        XCTAssertEqual(vm.game.history.count, 2, "no moves after the flag")
        XCTAssertTrue(vm.claimResult())
        XCTAssertFalse(vm.claimResult(), "one result per game")
        vm.stopClock()
    }

    func testGameIsSavedAndResumed() async throws {
        let vm = GameViewModel()
        vm.newGame(mode: .bot, level: .easy, playerColor: .white)
        XCTAssertNil(SavedGame.load())
        play(vm, "e2", "e4")
        try await waitForBot(vm)
        let saved = try XCTUnwrap(SavedGame.load())
        let other = GameViewModel()
        other.resume(saved)
        XCTAssertEqual(other.game.history.map(\.san), vm.game.history.map(\.san))
        XCTAssertEqual(other.mode, .bot)
        XCTAssertEqual(other.botLevel, .easy)
    }

    /// Closing the app while the bot thinks must not leave the game stuck on its turn.
    func testResumingOnTheBotsTurnMakesItMove() async throws {
        let vm = GameViewModel()
        vm.resume(SavedGame(moves: "e2e4", isBot: true, level: .beginner, playerColor: "w", clock: .none, whiteTime: 0, blackTime: 0))
        XCTAssertTrue(vm.thinking)
        try await waitForBot(vm)
        XCTAssertEqual(vm.game.history.count, 2)
    }

    func testOpeningANewBoardKeepsTheSavedGame() {
        let vm = GameViewModel()
        vm.newGame(mode: .oneVOne)
        play(vm, "e2", "e4")
        vm.newGame(mode: .oneVOne)
        vm.saveGame() // what leaving the screen does
        XCTAssertEqual(SavedGame.load()?.moves, "e2e4")
    }

    func testFinishedGameIsNotOfferedAgain() {
        let vm = GameViewModel()
        vm.newGame(mode: .oneVOne)
        for (a, b) in [("f2", "f3"), ("e7", "e5"), ("g2", "g4")] { play(vm, a, b) }
        XCTAssertNotNil(SavedGame.load())
        play(vm, "d8", "h4")
        XCTAssertTrue(vm.isOver)
        XCTAssertNil(SavedGame.load())
    }

    func testClock() {
        let vm = GameViewModel()
        vm.newGame(mode: .oneVOne, clock: .fifteen)
        play(vm, "e2", "e4")
        XCTAssertEqual(vm.whiteTime, 910)
        vm.spend(100)
        XCTAssertEqual(vm.blackTime, 800)
        vm.spend(5000)
        XCTAssertEqual(vm.flagged, .black)
        XCTAssertEqual(vm.statusText.key, "timeout")
        XCTAssertEqual(vm.statusText.winner, .white)
        XCTAssertTrue(vm.showResult)
        play(vm, "e7", "e5")
        XCTAssertEqual(vm.game.history.count, 1, "no moves after the flag falls")
    }

    func testDragPlaysLegalMovesOnly() {
        let vm = GameViewModel()
        vm.newGame(mode: .oneVOne)
        vm.beginDrag(from: square("e2"))
        vm.endDrag(from: square("e2"), to: square("e5"))
        XCTAssertEqual(vm.game.history.count, 0)
        vm.beginDrag(from: square("e2"))
        vm.endDrag(from: square("e2"), to: square("e4"))
        XCTAssertEqual(vm.game.history.map(\.san), ["e4"])
    }

    func testHintGoesFromPieceToMove() async throws {
        let vm = GameViewModel()
        vm.newGame(from: CoachStore.decode("e2e4,e7e5,g1f3,d8g5"), mode: .bot, level: .easy)
        vm.requestHint()
        for _ in 0..<200 where vm.hintLoading { try await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertEqual(vm.hint?.from, square("f3"))
        XCTAssertNil(vm.hint?.to)
        vm.requestHint()
        XCTAssertEqual(vm.hint?.to, square("g5"))
        play(vm, "f3", "g5")
        XCTAssertNil(vm.hint)
        try await waitForBot(vm)
    }
}

final class MaterialTests: XCTestCase {
    func testCapturedPiecesAndLead() {
        let g = ChessGame()
        for r in CoachStore.decode("e2e4,d7d5,e4d5,d8d5,b1c3,d5g2,f1g2") { g.makeMove(from: r.from, to: r.to) }
        XCTAssertEqual(g.captured(by: .white), [.queen, .pawn])
        XCTAssertEqual(g.captured(by: .black), [.pawn, .pawn])
        XCTAssertEqual(g.materialLead(for: .white), 8)
        XCTAssertEqual(g.materialLead(for: .black), -8)
    }

    func testPromotionIsNotACapture() {
        let g = ChessGame()
        for r in try! PGN.parse("1. a4 b5 2. axb5 a6 3. bxa6 Nc6 4. a7 Rb8 5. a8=Q *") { g.makeMove(from: r.from, to: r.to, promotion: r.promotion) }
        XCTAssertEqual(g.captured(by: .black), [])
        XCTAssertEqual(g.captured(by: .white), [.pawn, .pawn])
    }

    func testTimeoutNeedsMatingMaterial() {
        let g = game(fen: "4k3/8/8/8/8/8/4P3/2B1K3 w - - 0 1")
        XCTAssertTrue(g.canPossiblyMate(.white))
        XCTAssertFalse(g.canPossiblyMate(.black))
    }
}

final class LanguageTests: XCTestCase {
    func testFollowsTheDeviceUntilChosen() {
        XCTAssertEqual(Loc.deviceLanguage(["pt-PT", "en-GB"]), .pt)
        XCTAssertEqual(Loc.deviceLanguage(["pt-BR"]), .pt)
        XCTAssertEqual(Loc.deviceLanguage(["fr-FR", "pt-PT"]), .en)
        XCTAssertEqual(Loc.deviceLanguage([]), .en)
    }

    func testSpokenMoves() {
        let records = CoachStore.decode("e2e4,e7e5,f1c4,b8c6,d1h5,g8f6,h5f7")
        XCTAssertEqual(spokenMove(records[2], .pt), "bispo branco de f1 para c4")
        XCTAssertEqual(spokenMove(records[6], .pt), "dama branca de h5 captura em f7, xeque-mate")
        XCTAssertEqual(spokenMove(records[6], .en), "white queen from h5 takes on f7, checkmate")
    }
}
