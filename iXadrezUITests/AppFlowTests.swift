import XCTest

/// Drives the real app through the main flows, the way a player would.
final class AppFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    private func launch(_ lang: String = "pt", _ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-xadrez-lang", lang] + extra
        app.launch()
        let skip = app.buttons["intro-skip"]
        if skip.waitForExistence(timeout: 5) { skip.tap() }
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

    /// Starts a game, accepting the warning when an earlier one is still unfinished.
    private func start(_ id: String) {
        app.buttons[id].tap()
        let replace = app.buttons["Começar outra"]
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
        app.segmentedControls.buttons["Pretas"].tap()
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
        reach(app.buttons["mode-coach"])
        app.buttons["mode-coach"].tap()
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
        reach(app.buttons["mode-tutorial"])
        app.buttons["mode-tutorial"].tap()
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
    }
}
