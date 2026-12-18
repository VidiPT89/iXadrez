import XCTest

/// Generates the App Store screenshots by driving the real app. Skipped in normal test runs;
/// enable with `TEST_RUNNER_STORE_SHOTS=1 xcodebuild test -only-testing:iXadrezUITests ...` and
/// export the attachments from the .xcresult bundle.
final class StoreScreenshots: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(ProcessInfo.processInfo.environment["STORE_SHOTS"] == "1", "Set STORE_SHOTS=1 to generate store screenshots")
    }

    func testPortuguese() { captureAll(lang: "pt") }
    func testEnglish() { captureAll(lang: "en") }

    private func captureAll(lang: String) {
        // 2. The Coach reviewing a game where Black hangs the queen (3...Qg5) and White misses it (4.a3)
        var app = launch(lang: lang)
        app.buttons["mode-1v1"].tap()
        app.buttons["clock-none"].tap()
        app.buttons["start-game"].tap()
        let coachBoard = app.otherElements["chess-board"]
        XCTAssertTrue(coachBoard.waitForExistence(timeout: 5))
        for (from, to) in [("e2", "e4"), ("e7", "e5"), ("g1", "f3"), ("d8", "g5"), ("a2", "a3"), ("g5", "d2")] {
            tap(coachBoard, from); tap(coachBoard, to)
            usleep(700_000)
        }
        app.buttons["coach-review"].tap()
        XCTAssertTrue(app.otherElements["coach-board"].waitForExistence(timeout: 60))
        // On a phone the board and the explanation of the blunder fit together; a tablet needs a nudge.
        if UIDevice.current.userInterfaceIdiom == .pad { self.app(scrollBy: 0.2) }
        shot(app, "\(lang)-2-coach")

        // 1. Home, now with that review and the exercises it left
        app = launch(lang: lang, keepTraining: true)
        shot(app, "\(lang)-1-menu")

        // 3. The Coach's progress page
        app.buttons["tab-coach"].tap()
        sleep(1)
        shot(app, "\(lang)-3-progress")

        // 4. A game against the bot, with a piece selected to show its legal moves
        app = launch(lang: lang)
        app.buttons["mode-bot"].tap()
        app.buttons["level-medium"].tap()
        app.buttons["start-game"].tap()
        let board = app.otherElements["chess-board"]
        XCTAssertTrue(board.waitForExistence(timeout: 5))
        for (from, to) in [("e2", "e4"), ("d2", "d4"), ("g1", "f3")] {
            tap(board, from); tap(board, to)
            sleep(3) // the bot always "thinks" for a moment
        }
        tap(board, "f1")
        shot(app, "\(lang)-4-game")

        // 5. Tutorial, with the knight's moves highlighted
        app = launch(lang: lang)
        app.buttons["tab-learn"].tap()
        app.buttons["lesson-0"].tap()
        let lessonBoard = app.otherElements["chess-board"]
        XCTAssertTrue(lessonBoard.waitForExistence(timeout: 5))
        tap(lessonBoard, "d4")
        shot(app, "\(lang)-5-tutorial")

        // 6. Multiplayer lobby
        app = launch(lang: lang)
        reach(app.buttons["mode-multiplayer"])
        app.buttons["mode-multiplayer"].tap()
        let name = app.textFields["mp-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText((lang == "pt" ? "Vidi" : "Alex") + "\n") // return dismisses the keyboard
        shot(app, "\(lang)-6-multiplayer")

        // 7. An exercise to solve
        app = launch(lang: lang)
        app.buttons["mode-training"].tap()
        XCTAssertTrue(app.otherElements["training-board"].waitForExistence(timeout: 5))
        shot(app, "\(lang)-7-training")

        // 8. The light appearance with the classic board
        app = launch(lang: lang, extra: ["-xadrez-appearance", "light", "-xadrez-board-theme", "classic"])
        app.buttons["mode-1v1"].tap()
        app.buttons["clock-ten"].tap()
        app.buttons["start-game"].tap()
        let lightBoard = app.otherElements["chess-board"]
        XCTAssertTrue(lightBoard.waitForExistence(timeout: 5))
        for (from, to) in [("e2", "e4"), ("e7", "e5"), ("g1", "f3"), ("b8", "c6"), ("f1", "c4"), ("g8", "f6")] {
            tap(lightBoard, from); tap(lightBoard, to)
            usleep(700_000)
        }
        tap(lightBoard, "d2")
        shot(app, "\(lang)-8-light")
    }

    private func launch(lang: String, keepTraining: Bool = false, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.terminate()
        // Ignore what earlier runs saved.
        app.launchArguments = ["-xadrez-lang", lang, "-playerName", "", "-xadrez-bot-side", "w", "-xadrez-bot-clock", "none",
                               "-xadrez-appearance", "dark", "-xadrez-board-theme", "aurora", "-xadrez-saved-game", "none"]
            + (keepTraining ? [] : ["-xadrez-training", "none"]) + extra
        app.launch()
        let skip = app.buttons["intro-skip"]
        // The intro leaves by itself after a couple of seconds; tapping it would race with that.
        _ = skip.waitForExistence(timeout: 5)
        XCTAssertTrue(skip.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.buttons["mode-bot"].waitForExistence(timeout: 5))
        return app
    }

    /// Scrolls the menu until the card is on screen.
    private func reach(_ element: XCUIElement) {
        for _ in 0..<6 where !element.isHittable { app(scrollBy: 0.3) }
        XCTAssertTrue(element.isHittable)
    }

    private func app(scrollBy amount: CGFloat) {
        let app = XCUIApplication()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.8))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.8 - amount)))
    }

    /// Taps a square ("e2") on a board shown from White's side.
    private func tap(_ board: XCUIElement, _ square: String) {
        let chars = Array(square)
        let col = Double(Array("abcdefgh").firstIndex(of: chars[0])!)
        let row = Double(8 - Int(String(chars[1]))!)
        board.coordinate(withNormalizedOffset: CGVector(dx: (col + 0.5) / 8, dy: (row + 0.5) / 8)).tap()
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        sleep(1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
