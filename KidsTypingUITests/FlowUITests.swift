import XCTest

final class FlowUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        executionTimeAllowance = 900
    }

    private func shot(_ name: String) {
        let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        capture.name = name
        capture.lifetime = .keepAlways
        add(capture)
    }

    private func run(ui: String, practice: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(\(ui))", "-AppleLocale", ui == "ja" ? "ja_JP" : "en_US"]
        app.launch()

        let next = app.buttons["game.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 15))
        if ui == "en" { app.segmentedControls["game.uiLanguage"].buttons["English"].tap() }
        app.buttons["game.lang.\(practice)"].tap()
        shot("store-\(ui)-01-language")
        next.tap()

        let confirm = app.buttons["game.partner.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        app.buttons["game.partner.shiba"].tap()
        shot("store-\(ui)-02-partner")
        confirm.tap()

        let stage = app.buttons["game.stage.0.0"]
        XCTAssertTrue(stage.waitForExistence(timeout: 5))
        shot("store-\(ui)-03-map")
        stage.tap()
        let start = app.buttons["game.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        shot("store-\(ui)-04-stage")
        start.tap()

        let word = app.staticTexts["game.word"]
        XCTAssertTrue(word.waitForExistence(timeout: 5))
        XCTAssertFalse(app.keyboards.firstMatch.exists, "the system keyboard must not cover the game keyboard")
        for n in 0..<6 {
            guard word.waitForExistence(timeout: 3) else { break }
            for (i, c) in word.label.enumerated() {
                let key = app.buttons["key.\(c)"]
                XCTAssertTrue(key.waitForExistence(timeout: 3), "key.\(c)")
                key.tap()
                if n == 0 && i == 1 {
                    sleep(1)
                    shot("store-\(ui)-05-practice")
                }
            }
        }
        let clear = app.staticTexts["game.clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 8), "finishing the six drills shows the clear screen")
        sleep(1)
        shot("store-\(ui)-06-clear")
        app.buttons["game.done"].tap()

        app.tabBars.buttons.element(boundBy: 1).tap()
        let feed = app.buttons["game.feed"]
        XCTAssertTrue(feed.waitForExistence(timeout: 5))
        shot("store-\(ui)-07-partner")

        app.tabBars.buttons.element(boundBy: 0).tap()
        let locked = app.descendants(matching: .any).matching(identifier: "game.island.2").firstMatch
        XCTAssertTrue(locked.waitForExistence(timeout: 5))
        locked.tap()
        let answer = app.textFields["game.gate.answer"]
        XCTAssertTrue(answer.waitForExistence(timeout: 5), "a locked island opens the parental gate")
        let sum = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '+'")).firstMatch.label
        let numbers = sum.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        XCTAssertEqual(numbers.count, 2, sum)
        answer.tap()
        answer.typeText(String(numbers.reduce(0, +)))
        app.buttons["game.gate.ok"].tap()
        XCTAssertTrue(app.buttons["game.buy"].waitForExistence(timeout: 5), "the right answer shows the unlock sheet")
        sleep(1)
        if ui == "en" { shot("paid-01-paywall") }
    }

    func testStoreFlowJapanese() { run(ui: "ja", practice: "ja") }

    func testStoreFlowEnglish() { run(ui: "en", practice: "en") }

    func testReviewDemo() { run(ui: "en", practice: "en") }
}
