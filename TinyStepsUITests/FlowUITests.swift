import XCTest

@MainActor
final class FlowUITests: XCTestCase {
    private let pages = [
        ("home", "edit.step", "01-home"),
        ("templates", "compose", "02-templates"),
        ("garden", "garden.share", "03-garden"),
        ("steps", "steps.start", "04-steps"),
        ("focus", "focus.timer", "05-focus"),
        ("done", "done.garden", "06-done"),
        ("stats", "stats.share", "07-stats"),
        ("card", "poster.preview", "08-card"),
        ("empty", "template.desk", "09-empty"),
        ("paywall", "closePaywall", "10-paywall")
    ]

    private func launch(_ state: String, language: String = "en", locale: String = "en_US") -> XCUIApplication {
        executionTimeAllowance = 900
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", state, "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        return app
    }

    private func find(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @discardableResult
    private func ready(_ id: String, in app: XCUIApplication, timeout: TimeInterval = 20) -> XCUIElement {
        let element = find(id, in: app)
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Missing \(id)")
        return element
    }

    private func capture(_ index: Int, _ language: String = "en", _ locale: String = "en_US", _ tag: String = "") {
        let (state, marker, page) = pages[index]
        let app = launch(state, language: language, locale: locale)
        defer { app.terminate() }
        let element = ready(marker, in: app, timeout: 90)
        sleep(1)
        XCTAssertFalse(app.alerts.firstMatch.exists, state)
        XCTAssertEqual(find("closePaywall", in: app).exists, state == "paywall")
        if state == "focus" { XCTAssertEqual(element.label, "02:00") }
        if state == "home" {
            let action = ["en": "Put loose pens", "zh-Hans": "把散落的笔", "ja": "散らばったペン"]
            if let expected = action[language] { XCTAssertTrue(element.label.contains(expected), element.label) }
            XCTAssertTrue(find("knock", in: app).exists)
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "store-" + tag + page
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testHome() { capture(0) }
    func testTemplates() { capture(1) }
    func testGarden() { capture(2) }
    func testSteps() { capture(3) }
    func testFocus() { capture(4) }
    func testDone() { capture(5) }
    func testStats() { capture(6) }
    func testCard() { capture(7) }
    func testEmpty() { capture(8) }
    func testPaywall() { capture(9) }

    func testChineseScreens() {
        for index in 0...2 { capture(index, "zh-Hans", "zh_CN", "zh-") }
    }

    func testJapaneseScreens() {
        for index in 0...2 { capture(index, "ja", "ja_JP", "ja-") }
    }

    private func tap(_ id: String, in app: XCUIApplication) {
        let button = ready(id, in: app)
        let stop = Date().addingTimeInterval(12)
        var swipes = 0
        while Date() < stop {
            if button.exists && button.isEnabled {
                if button.isHittable {
                    button.tap()
                    return
                }
                if swipes < 3 && button.frame.midY > app.frame.midY {
                    app.swipeUp()
                    swipes += 1
                }
            }
            Thread.sleep(forTimeInterval: 0.15)
        }
        XCTFail("Could not tap \(id)")
    }

    private func waitForStep(after prior: String? = nil, expected: String? = nil,
                             in app: XCUIApplication, timeout: TimeInterval = 20) -> String {
        let actions = app.descendants(matching: .any).matching(identifier: "edit.step")
        let knocks = app.descendants(matching: .any).matching(identifier: "knock")
        let stop = Date().addingTimeInterval(timeout)
        while Date() < stop {
            if actions.count == 1, knocks.count == 1,
               actions.firstMatch.isEnabled, knocks.firstMatch.isEnabled {
                let title = actions.firstMatch.label
                if !title.isEmpty, title != prior, expected == nil || title == expected { return title }
            }
            Thread.sleep(forTimeInterval: 0.15)
        }
        XCTFail("Timed out waiting for a single enabled step card with the expected title")
        return ""
    }

    func testSwitchTasksAndReturnToOriginalStep() {
        let app = launch("home")
        defer { app.terminate() }
        let first = waitForStep(in: app, timeout: 90)
        tap("task.next", in: app)
        let other = waitForStep(after: first, in: app)
        tap("task.previous", in: app)
        XCTAssertEqual(waitForStep(after: other, expected: first, in: app), first)
    }

    func testSplitOnlyCurrentStepThenRestoreIt() {
        let app = launch("home")
        defer { app.terminate() }
        let original = waitForStep(in: app, timeout: 90)
        tap("split.open", in: app)
        let input = ready("split.input", in: app)
        input.tap()
        input.typeText("Find the pen cup\nPick up one pen")
        tap("split.cancel", in: app)
        let keep = app.alerts.buttons["Keep editing"]
        XCTAssertTrue(keep.waitForExistence(timeout: 5))
        keep.tap()
        XCTAssertTrue((input.value as? String)?.contains("Pick up one pen") == true)
        if app.keyboards.firstMatch.exists { app.swipeUp() }
        tap("split.apply", in: app)
        let first = waitForStep(after: original, expected: "Find the pen cup", in: app)
        tap("split.undo", in: app)
        XCTAssertEqual(waitForStep(after: first, expected: original, in: app), original)
        XCTAssertFalse(find("split.undo", in: app).exists)
        XCTAssertTrue(find("undo", in: app).exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testDiscardSplitLeavesOriginalStep() {
        let app = launch("home")
        defer { app.terminate() }
        let original = waitForStep(in: app, timeout: 90)
        tap("split.open", in: app)
        let input = ready("split.input", in: app)
        input.tap()
        input.typeText("Only a draft")
        tap("split.cancel", in: app)
        let leave = app.alerts.buttons["Discard split"]
        XCTAssertTrue(leave.waitForExistence(timeout: 5))
        leave.tap()
        XCTAssertEqual(waitForStep(expected: original, in: app), original)
        XCTAssertFalse(find("split.undo", in: app).exists)
    }

    func testStartInTwoTapsThenFocusUndoAndSkip() {
        let app = launch("empty")
        defer { app.terminate() }
        ready("template.desk", in: app, timeout: 90)
        tap("template.desk", in: app)
        tap("steps.start", in: app)
        let first = waitForStep(in: app)
        XCTAssertFalse(find("undo", in: app).exists)
        tap("focus.two", in: app)
        XCTAssertEqual(ready("focus.timer", in: app).label, "02:00")
        tap("focus.done", in: app)
        let second = waitForStep(after: first, in: app)
        tap("undo", in: app)
        XCTAssertEqual(waitForStep(after: second, expected: first, in: app), first)
        tap("skip", in: app)
        XCTAssertEqual(waitForStep(after: first, expected: second, in: app), second)
        XCTAssertFalse(find("undo", in: app).exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testCompleteUndoAndPlaceInGarden() {
        let app = launch("home")
        defer { app.terminate() }
        var step = waitForStep(in: app, timeout: 90)
        for _ in 0..<3 {
            tap("knock", in: app)
            step = waitForStep(after: step, in: app)
        }
        XCTAssertFalse(ready("skip", in: app).isEnabled)
        tap("knock", in: app)
        tap("done.undo", in: app)
        XCTAssertEqual(waitForStep(expected: step, in: app), step)
        tap("knock", in: app)
        tap("done.garden", in: app)
        ready("garden.share", in: app)
        tap("tab.3", in: app)
        ready("stats.share", in: app)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertFalse(find("closePaywall", in: app).exists)
    }
}
