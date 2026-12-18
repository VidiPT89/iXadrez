import XCTest

/// A real online game between two devices. Skipped in normal runs, because it needs both sides:
/// run the host with `TEST_RUNNER_MP_ROLE=host`, read the `MP_ROOM=` line it prints, and run the
/// guest on another device with `TEST_RUNNER_MP_ROLE=guest TEST_RUNNER_MP_ROOM=<code>`.
final class TwoDeviceGame: XCTestCase {
    private let app = XCUIApplication()
    private var env: [String: String] { ProcessInfo.processInfo.environment }

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(env["MP_ROLE"] != nil, "Set MP_ROLE=host or guest to play a two-device game")
    }

    func testFoolsMateOnline() throws {
        let host = env["MP_ROLE"] == "host"
        app.launchArguments = ["-xadrez-lang", "en", "-playerName", host ? "Host" : "Guest"]
        app.launch()
        let skip = app.buttons["intro-skip"]
        // The intro leaves by itself after a couple of seconds; tapping it would race with that.
        _ = skip.waitForExistence(timeout: 5)
        XCTAssertTrue(skip.waitForNonExistence(timeout: 8))
        let card = app.buttons["mode-multiplayer"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        for _ in 0..<8 where !card.isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.45)))
        }
        card.tap()

        if host {
            app.buttons["mp-create"].tap()
            let code = app.staticTexts.matching(NSPredicate(format: "label MATCHES '[A-Z0-9]{6}'")).firstMatch
            XCTAssertTrue(code.waitForExistence(timeout: 30), "no room code")
            print("MP_ROOM=\(code.label)")
        } else {
            app.buttons["mp-join-room"].tap()
            let field = app.textFields["mp-code"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(try XCTUnwrap(env["MP_ROOM"]))
            app.buttons["mp-join"].tap()
        }
        XCTAssertTrue(app.otherElements["chess-board"].waitForExistence(timeout: 240), "the game never started")

        // 1. f3 e5 2. g4 Qh4#: the host is White, and each side waits for the other's move to arrive.
        for (i, move) in [("f2", "f3", "white pawn"), ("e7", "e5", "black pawn"), ("g2", "g4", "white pawn"), ("d8", "h4", "black queen")].enumerated() {
            let target = app.buttons["sq-\(move.1)"]
            if host == (i % 2 == 0) {
                app.buttons["sq-\(move.0)"].tap()
                target.tap()
            }
            expectation(for: NSPredicate(format: "label CONTAINS[c] %@", move.2), evaluatedWith: target)
            waitForExpectations(timeout: 60)
            print("MP_MOVE=\(move.0)\(move.1)")
        }
        sleep(3)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = host ? "online-host" : "online-guest"
        shot.lifetime = .keepAlways
        add(shot)
        let over = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'checkmate'")).firstMatch
        XCTAssertTrue(over.waitForExistence(timeout: 10), "both sides must see the mate")
    }
}
