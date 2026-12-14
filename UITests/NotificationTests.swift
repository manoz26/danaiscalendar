import XCTest

/// A real notification of the system, on its own because it takes minutes: the question, the
/// water reminder two minutes after the launch (`-DCWaterSoon`) with the app in the
/// background, and its button "I drank", which counts a glass without opening the app.
/// Only on the iPad, the simulator that has been up for long: on an iPhone booted a moment
/// ago the system may not even ask for the permission.
final class NotificationTests: XCTestCase {
    @MainActor
    func testRealWaterReminder() throws {
        guard isPad else { throw XCTSkip("The real notification is checked on the iPad.") }
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let launched = Date()
        let app = launch(language: "en", region: "US", extraArguments: ["-DCWaterSoon", "YES"])
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(element(app, "page.title").waitForExistence(timeout: 20))
        tapBarButton(app, "settings.button", label: "Settings")
        let row = app.buttons["settings.reminders"]
        XCTAssertTrue(revealInSettings(app, row))
        row.tap()
        let water = app.switches["reminders.water"]
        XCTAssertTrue(water.waitForExistence(timeout: 10))
        water.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 10) {
            allow.tap()
        }
        let summary = element(app, "debug.reminders")
        let set = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "allowed: water 1, creatine 0, snack 0, sleep 0"), object: summary
        )
        XCTAssertEqual(XCTWaiter().wait(for: [set], timeout: 10), .completed, summary.label)
        XCTAssertTrue(app.staticTexts["Glasses today: 0"].waitForExistence(timeout: 10))
        save(app, "en-portrait-notification-set")
        settle(2)
        let system = element(app, "debug.notifications")
        print("NOTIFICATIONS set: \(system.label)")
        XCTAssertTrue(system.label.hasPrefix("waiting 1, "), system.label)
        XCUIDevice.shared.press(.home)

        // The banner stays for about five seconds, less than it can take to look for it here:
        // past its minute the reminder waits in the Notification Center.
        settle(max(5, 135 - Date().timeIntervalSince(launched)))
        let reminder = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Time for water")).firstMatch
        for x in [0.5, 0.2] where !reminder.exists {
            springboard.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.002))
                .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.75)))
            settle(2)
        }
        save(app, "en-portrait-notification-water")
        if !reminder.waitForExistence(timeout: 5) {
            let screen = springboard.debugDescription
            app.activate()
            settle(3)
            XCTFail("The water reminder did not come. The system: \(system.label) at \(Date())\n\(screen)")
            return
        }

        let drank = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "I drank")).firstMatch
        for _ in 0..<3 where !drank.exists {
            reminder.press(forDuration: 1.5)
            settle(1.5)
        }
        save(app, "en-portrait-notification-water-button")
        XCTAssertTrue(drank.exists, "No button under the reminder\n\(springboard.debugDescription)")
        drank.tap()
        settle(3)
        app.activate()
        XCTAssertTrue(app.staticTexts["Glasses today: 1"].waitForExistence(timeout: 15), "The glass was not counted")
        save(app, "en-portrait-reminders-glass")
    }
}
