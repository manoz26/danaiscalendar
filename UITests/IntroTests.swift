import XCTest

/// Prompt 10: the three screens of the very first launch, then the planner, and never again.
final class IntroTests: XCTestCase {
    @MainActor
    func testIntroGreek() throws {
        try checkIntro(language: "el", region: "GR")
    }

    @MainActor
    func testIntroEnglish() throws {
        try checkIntro(language: "en", region: "US")
    }

    @MainActor
    func testIntroLandscape() throws {
        try XCTSkipUnless(isPad, "iPad only")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch(language: "el", region: "GR", extraArguments: ["-DCIntro", "yes"])
        waitForOrientation(app, landscape: true)
        for step in 1...3 {
            XCTAssertTrue(element(app, "intro.title.\(step)").waitForExistence(timeout: 20), "Screen \(step) did not appear")
            settle(4)
            save(app, "el-landscape-intro-\(step)")
            tap(app, "intro.next")
        }
    }

    @MainActor
    private func checkIntro(language: String, region: String) throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = launch(language: language, region: region, extraArguments: ["-DCIntro", "yes"])
        for step in 1...3 {
            let title = element(app, "intro.title.\(step)")
            XCTAssertTrue(title.waitForExistence(timeout: 20), "Screen \(step) did not appear")
            XCTAssertTrue(app.windows.firstMatch.frame.contains(title.frame), "The title runs off the screen: \(title.frame)")
            settle(4)
            save(app, "\(language)-portrait-intro-\(step)")
            tap(app, "intro.next")
        }
        XCTAssertTrue(element(app, "page.title").waitForExistence(timeout: 20), "The planner did not open after the introduction")
        XCTAssertFalse(element(app, "intro").exists)
    }
}
