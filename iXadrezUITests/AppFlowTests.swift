import XCTest

/// Drives the real app through the main flows, the way a player would.
final class AppFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    private func launch(_ lang: String = "pt", _ extra: [String] = []) {
        app = XCUIApplication()
        // Every test starts in the dark appearance, whatever an earlier one left behind.
        app.launchArguments = ["-xadrez-lang", lang, "-xadrez-appearance", "dark"] + extra
        app.launch()
        let skip = app.buttons["intro-skip"]
        // The intro leaves by itself after a couple of seconds; tapping it would race with that.
        _ = skip.waitForExistence(timeout: 5)
        XCTAssertTrue(skip.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.buttons["mode-bot"].waitForExistence(timeout: 5))
    }

    private func tap(_ squares: String...) { for s in squares { app.buttons["sq-\(s)"].tap() } }

    private func reach(_ element: XCUIElement) {
        for _ in 0..<8 where !element.isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.45)))
        }
        XCTAssertTrue(element.isHittable, "\(element)")
    }

    /// Picks an option in the new-game sheet and starts, accepting the warning when an earlier game is still unfinished.
    private func start(_ id: String) {
        app.buttons[id].tap()
        app.buttons["start-game"].tap()
        let replace = app.buttons.matching(NSPredicate(format: "label IN {'Começar outra', 'Start another'}")).firstMatch
        if replace.waitForExistence(timeout: 2) { replace.tap() }
        XCTAssertTrue(app.otherElements["chess-board"].waitForExistence(timeout: 5))
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testGameSurvivesClosingTheApp() {
        launch()
        app.buttons["mode-1v1"].tap()
        sleep(1)
        shot("clock-panel")
        start("clock-ten")
        tap("e2", "e4")
        XCTAssertTrue(app.buttons["sq-e4"].label.contains("peão branco"), app.buttons["sq-e4"].label)
        // Drag instead of tapping.
        app.buttons["sq-c7"].press(forDuration: 0.1, thenDragTo: app.buttons["sq-c5"])
        XCTAssertTrue(app.buttons["sq-c5"].label.contains("peão preto"), app.buttons["sq-c5"].label)
        XCTAssertTrue(app.staticTexts["clock-w"].exists)
        sleep(2)
        shot("game-clock")
        app.terminate()

        launch()
        shot("menu-continue")
        app.buttons["continue-game"].tap()
        XCTAssertTrue(app.buttons["sq-c5"].label.contains("peão preto"))
        XCTAssertNotEqual(app.staticTexts["clock-w"].label, "10:00", "the clock keeps what was spent")
    }

    func testPlayingBlackWithAHint() {
        launch()
        app.buttons["mode-bot"].tap()
        app.buttons["side-b"].tap()
        shot("bot-panel")
        start("level-easy")
        sleep(3) // the bot opens
        let hint = app.buttons["hint"]
        reach(hint)
        XCTAssertTrue(hint.isEnabled)
        hint.tap()
        sleep(4)
        hint.tap()
        XCTAssertFalse(hint.isEnabled)
        shot("bot-black-hint")
    }

    func testCoachThenTraining() {
        launch()
        app.buttons["tab-coach"].tap()
        let importButton = app.buttons["import-pgn"]
        reach(importButton)
        importButton.tap()
        let text = app.textViews["pgn-text"]
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.tap()
        text.typeText("1. e4 e5 2. Nf3 Qg5 3. Zz9")
        app.buttons["keyboard-done"].tap()
        reach(app.buttons["import-review"])
        app.buttons["import-review"].tap()
        XCTAssertTrue(app.staticTexts["import-error"].waitForExistence(timeout: 3))
        app.buttons["Cancelar"].tap()
        importButton.tap()
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.tap()
        text.typeText("1. e4 e5 2. Nf3 Qg5 3. a3 Qg6 4. Nxe5 Qxe4+ 5. Qe2 Qxe5")
        app.buttons["keyboard-done"].tap()
        shot("import")
        reach(app.buttons["import-review"])
        app.buttons["import-review"].tap()
        XCTAssertTrue(app.otherElements["coach-board"].waitForExistence(timeout: 90))
        shot("coach-top")
        reach(app.buttons["export-pgn"])
        shot("coach-bottom")
        app.buttons["Treinar os teus erros"].tap()
        XCTAssertTrue(app.otherElements["training-board"].waitForExistence(timeout: 5))
        shot("training")
    }

    func testTrainingStarterWrongThenRight() {
        // An unreadable saved value makes the app start from the built-in exercises, whatever ran before.
        launch("en", ["-xadrez-training", "none"])
        app.buttons["mode-training"].tap()
        let board = app.otherElements["training-board"]
        XCTAssertTrue(board.waitForExistence(timeout: 5))
        let feedback = app.staticTexts["training-feedback"]
        tap("a2", "a3")
        XCTAssertTrue(feedback.waitForExistence(timeout: 3))
        expectation(for: NSPredicate(format: "label CONTAINS 'There is better'"), evaluatedWith: feedback)
        waitForExpectations(timeout: 20)
        tap("f3", "g5")
        expectation(for: NSPredicate(format: "label CONTAINS 'well done'"), evaluatedWith: feedback)
        waitForExpectations(timeout: 5)
        shot("training-solved")
    }

    func testTutorialGoals() {
        launch("en")
        app.buttons["tab-learn"].tap()
        shot("learn")
        app.buttons["lesson-0"].tap()
        for (i, move) in [("g2", "g8"), ("e1", "g1"), ("f1", "c4"), ("c4", "e5"), ("b7", "e7")].enumerated() {
            let goal = app.staticTexts["lesson-goal"]
            reach(app.buttons["sq-\(move.0)"])
            if i == 0 {
                tap("a2", "a3")
                XCTAssertTrue(goal.label.contains("Not quite"), goal.label)
                sleep(2)
            }
            tap(move.0, move.1)
            XCTAssertTrue(goal.label.contains("Well done"), "lesson \(i + 1): \(goal.label)")
            if i == 2 { shot("tutorial") }
            if i < 4 {
                reach(app.buttons["Next"])
                app.buttons["Next"].tap()
            }
        }
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["lesson-4"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["lesson-4"].label.contains("Completed"), app.buttons["lesson-4"].label)
        shot("learn-done")
    }

    /// Sideways, the board keeps the height of the screen and everything else moves beside it.
    func testLandscapeGame() {
        launch("en")
        app.buttons["mode-bot"].tap()
        app.buttons["side-w"].tap()
        app.buttons["bot-clock-five"].tap()
        app.buttons["level-beginner"].tap()
        start("bot-clock-none")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(1)
        tap("e2", "e4")
        XCTAssertTrue(app.buttons["sq-e4"].label.contains("white pawn"), app.buttons["sq-e4"].label)
        sleep(3) // the bot answers
        XCTAssertTrue(app.buttons["undo"].isHittable)
        XCTAssertTrue(app.buttons["hint"].isHittable)
        XCTAssertTrue(app.buttons["game-back"].isHittable)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "game-landscape"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The light appearance, the Coach playing a game by itself, and the result of a game against the bot.
    func testLightAppearanceAndAutoplay() {
        launch("en")
        app.buttons["tab-settings"].tap()
        app.buttons["appearance-light"].tap()
        XCTAssertTrue(app.buttons["appearance-light"].isSelected)
        shot("light-settings")
        app.buttons["tab-play"].tap()
        shot("light-home")
        app.buttons["mode-1v1"].tap()
        shot("light-sheet")
        start("clock-none")
        // Fool's mate: Black wins.
        tap("f2", "f3", "e7", "e5", "g2", "g4", "d8")
        shot("light-game")
        tap("h4")
        let review = app.buttons["result-coach-review"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        sleep(1)
        shot("light-result")
        review.tap()
        XCTAssertTrue(app.otherElements["coach-board"].waitForExistence(timeout: 90))
        let next = app.buttons["coach-next"]
        app.buttons["coach-play"].tap()
        // Playing runs to the last move and stops there by itself.
        expectation(for: NSPredicate(format: "isEnabled == false"), evaluatedWith: next)
        waitForExpectations(timeout: 15)
        shot("light-coach")
        app.buttons["back"].tap()
        app.buttons["tab-settings"].tap()
        app.buttons["appearance-dark"].tap()
    }

    /// One device, no clock: a move can be taken back and played again, and the board changes colors.
    func testTakeBackAndSettings() {
        launch("en")
        app.buttons["tab-settings"].tap()
        app.buttons["theme-forest"].tap()
        XCTAssertTrue(app.buttons["theme-forest"].isSelected)
        shot("settings")
        app.buttons["tab-play"].tap()
        app.buttons["mode-1v1"].tap()
        start("clock-none")
        XCTAssertFalse(app.buttons["undo"].isEnabled)
        tap("e2", "e4")
        XCTAssertTrue(app.buttons["sq-e4"].label.contains("white pawn"), app.buttons["sq-e4"].label)
        app.buttons["undo"].tap()
        XCTAssertTrue(app.buttons["sq-e2"].label.contains("white pawn"), app.buttons["sq-e2"].label)
        app.buttons["redo"].tap()
        XCTAssertTrue(app.buttons["sq-e4"].label.contains("white pawn"), app.buttons["sq-e4"].label)
        tap("e7", "e5")
        // Looking back at the first move leaves the game alone; the button returns to the present.
        app.buttons["move-0"].tap()
        XCTAssertTrue(app.buttons["sq-e7"].label.contains("black pawn"), app.buttons["sq-e7"].label)
        app.buttons["back-to-live"].tap()
        XCTAssertTrue(app.buttons["sq-e5"].label.contains("black pawn"), app.buttons["sq-e5"].label)
        tap("g1")
        shot("game-forest")
        app.buttons["flip-board"].tap()
        app.buttons["game-back"].tap()
        XCTAssertTrue(app.buttons["continue-game"].waitForExistence(timeout: 3))
        app.buttons["tab-settings"].tap()
        app.buttons["theme-aurora"].tap()
    }
}
