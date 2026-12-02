import XCTest

/// Prompt 9: the home screen widget. The UI tests cannot put a widget on the home screen,
/// so `-DCWidgetPreview YES` makes the app draw the widget's face in its three sizes with
/// what it leaves for the widget (`debug.widget` says what that is).
final class WidgetTests: XCTestCase {
    @MainActor
    func testWidgetGreek() throws {
        try checkWidget(language: "el", region: "GR")
    }

    @MainActor
    func testWidgetEnglish() throws {
        try checkWidget(language: "en", region: "US")
    }

    /// Nothing yet: no calendar, nothing to buy.
    @MainActor
    func testEmptyWidgetEnglish() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = launch(language: "en", region: "US", extraArguments: ["-DCWidgetPreview", "YES", "-DCToday", "2029-03-21"])
        XCTAssertTrue(element(app, "widget.medium").waitForExistence(timeout: 20), "No widget preview")
        XCTAssertTrue(waitForLabel(element(app, "debug.widget"), "events 0, tobuy 0, allowed false"))
        settle()
        save(app, "en-portrait-widget-empty")
    }

    @MainActor
    private func checkWidget(language: String, region: String) throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = launch(language: language, region: region, extraArguments: [
            "-DCWidgetPreview", "YES", "-DCToday", "2029-03-21", "-DCSampleEvents", "YES", "-DCSampleLists", "YES",
        ])
        for id in ["widget.small", "widget.small.empty", "widget.medium", "widget.large", "widget.medium.noCalendar"] {
            XCTAssertTrue(element(app, id).waitForExistence(timeout: 20), "\(id) is not drawn")
        }
        let summary = element(app, "debug.widget")
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        let fed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'allowed true' AND NOT (label CONTAINS 'tobuy 0')"), object: summary)
        XCTAssertEqual(XCTWaiter().wait(for: [fed], timeout: 10), .completed, "The widget got no events or things to buy: \(summary.label)")
        XCTAssertFalse(summary.label.hasPrefix("events 0"), "No events for the widget: \(summary.label)")
        settle()
        save(app, "\(language)-portrait-widget")
    }

    @MainActor
    private func waitForLabel(_ element: XCUIElement, _ label: String, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
