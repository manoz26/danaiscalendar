import XCTest

/// What helps her every day: the reminders (Settings → Reminders), the habits under the
/// notes of the week page, and the photos of what she eats.
///
/// The reminders' screen is checked with a made-up notification center in memory
/// (`-DCFakeNotifications`); `testRealWaterReminder` waits for a real one.
final class DailyTests: XCTestCase {
    private static let today = ["-DCToday", "2029-03-21"]

    // MARK: - Reminders

    @MainActor
    func testRemindersEnglish() throws {
        try reminders(language: "en", region: "US", training: "Next: Kick boxing")
    }

    @MainActor
    func testRemindersGreek() throws {
        try reminders(language: "el", region: "GR", training: "Επόμενη: Kick boxing")
    }

    /// All off at first; each switch asks (the first one) and sets its reminders.
    @MainActor
    private func reminders(language: String, region: String, training: String) throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let arguments = Self.today + ["-DCSampleEvents", "YES", "-DCFakeNotifications", "ask"]
        var app = launch(language: language, region: region, extraArguments: arguments)
        waitForPage(app, "2029-03")
        openSettings(app)
        let row = app.buttons["settings.reminders"]
        XCTAssertTrue(revealInSettings(app, row), "No Reminders in Settings")
        settle()
        save(app, "\(language)-portrait-settings-everyday")
        row.tap()

        let water = app.switches["reminders.water"]
        XCTAssertTrue(water.waitForExistence(timeout: 10), "The reminders did not open")
        XCTAssertEqual(element(app, "debug.reminders").label, "notAsked: water 0, creatine 0, snack 0, sleep 0")
        settle()
        save(app, "\(language)-portrait-reminders-off")

        // From the last one up, so that the sections that open do not push the next switch away.
        for (name, expected) in [
            ("sleep", "water 0, creatine 0, snack 0, sleep 30"), ("snack", "water 0, creatine 0, snack 2, sleep 30"),
            ("creatine", "water 0, creatine 1, snack 2, sleep 30"), ("water", "water 7, creatine 1, snack 2, sleep 30"),
        ] {
            let toggle = app.switches["reminders.\(name)"]
            scroll(app, to: toggle)
            turn(toggle, "1")
            XCTAssertTrue(wait(element(app, "debug.reminders"), label: "allowed: \(expected)"), element(app, "debug.reminders").label)
        }
        settle()
        save(app, "\(language)-portrait-reminders-on")
        let next = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", training)).firstMatch
        scroll(app, to: next)
        settle()
        save(app, "\(language)-portrait-reminders-on-training")
        let tonight = element(app, "reminders.sleep.tonight")
        scroll(app, to: tonight)
        XCTAssertTrue(tonight.label.contains("3"), tonight.label)
        app.swipeUp()
        settle()
        save(app, "\(language)-portrait-reminders-on-sleep")

        // Off again: nothing is left of it.
        let sleep = app.switches["reminders.sleep"]
        scroll(app, to: sleep)
        turn(sleep, "0")
        XCTAssertTrue(wait(element(app, "debug.reminders"), label: "allowed: water 7, creatine 1, snack 2, sleep 0"), element(app, "debug.reminders").label)

        // Kept after the app is closed.
        app.terminate()
        app = launch(language: language, region: region, extraArguments: arguments, reset: false)
        waitForPage(app, "2029-03")
        XCTAssertTrue(
            wait(element(app, "debug.reminders"), label: "notAsked: water 7, creatine 1, snack 2, sleep 0"),
            element(app, "debug.reminders").label
        )
    }

    /// Notifications refused: the screen says so and leads to the Settings app.
    @MainActor
    func testRemindersWhenNotificationsAreRefused() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = launch(language: "el", region: "GR", extraArguments: Self.today + ["-DCFakeNotifications", "no"])
        waitForPage(app, "2029-03")
        openSettings(app)
        let row = app.buttons["settings.reminders"]
        XCTAssertTrue(revealInSettings(app, row))
        row.tap()
        XCTAssertTrue(app.buttons["reminders.openSettings"].waitForExistence(timeout: 10), "Nothing says that notifications are off")
        // The snack without the Apple Calendar: the button that connects it.
        let snack = app.switches["reminders.snack"]
        scroll(app, to: snack)
        turn(snack, "1")
        settle()
        save(app, "el-portrait-reminders-refused")
    }

    /// A real notification of the system: the question, the reminder on the home screen two
    /// minutes later, and its button "I drank", which counts a glass.
    @MainActor
    func testRealWaterReminder() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = launch(language: "en", region: "US", extraArguments: ["-DCWaterSoon", "YES"])
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(element(app, "page.title").waitForExistence(timeout: 20))
        openSettings(app)
        let row = app.buttons["settings.reminders"]
        XCTAssertTrue(revealInSettings(app, row))
        row.tap()
        let water = app.switches["reminders.water"]
        XCTAssertTrue(water.waitForExistence(timeout: 10))
        turn(water, "1")
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 10) {
            allow.tap()
        }
        XCTAssertTrue(wait(element(app, "debug.reminders"), label: "allowed: water 1, creatine 0, snack 0, sleep 0"), element(app, "debug.reminders").label)
        XCTAssertTrue(app.staticTexts["Glasses today: 0"].waitForExistence(timeout: 10))
        settle(2)

        XCUIDevice.shared.press(.home)
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Time for water")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 170), "The water reminder did not come")
        // The banner stays for about five seconds: hold it down at once.
        let drank = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "I drank")).firstMatch
        if banner.exists {
            banner.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        }
        if !drank.waitForExistence(timeout: 5) {
            // It is gone: from the Notification Center, where it stays.
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.002))
                .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7)))
            settle(1.5)
            save(app, "en-portrait-notification-water")
            XCTAssertTrue(banner.waitForExistence(timeout: 10), springboard.debugDescription)
            banner.press(forDuration: 1.5)
        }
        XCTAssertTrue(drank.waitForExistence(timeout: 10), "No button under the reminder\n\(springboard.debugDescription)")
        settle()
        save(app, "en-portrait-notification-water-button")
        drank.tap()
        settle(3)
        app.activate()
        XCTAssertTrue(app.staticTexts["Glasses today: 1"].waitForExistence(timeout: 15), "The glass was not counted")
        save(app, "en-portrait-reminders-glass")
    }

    // MARK: - Habits

    /// Turned on in Settings, printed on the week page, ticked (here with a finger), and not
    /// on the weeks before.
    @MainActor
    func testHabitsGreek() throws {
        guard isPad else { throw XCTSkip("Ticked on the iPad; the iPhone only shows them.") }
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = launch(language: "el", region: "GR", extraArguments: Self.today + [
            "-DCOpenPage", "week:2029-03-19", "-DCSampleEvents", "YES", "-DCDrawWithFinger", "YES",
        ])
        waitForOrientation(app, landscape: false)
        waitForPage(app, "week:2029-03-19")
        XCTAssertFalse(element(app, "habit.1").exists, "The habits are off at first")

        openSettings(app)
        let row = app.buttons["settings.habits"]
        XCTAssertTrue(revealInSettings(app, row), "No Habits in Settings")
        row.tap()
        let toggle = app.switches["habits.on"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        settle()
        save(app, "el-portrait-habits-off")
        turn(toggle, "1")
        XCTAssertTrue(app.textFields["habits.name"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields.matching(identifier: "habits.name").count, 4)
        settle()
        save(app, "el-portrait-habits-on")

        // One more, of her own.
        tap(app, "habits.add")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "The new field is not ready to type in")
        app.typeText("Διάβασμα\n")
        settle()
        save(app, "el-portrait-habits-five")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap(app, "settings.done")
        waitForPage(app, "week:2029-03-19")
        XCTAssertTrue(element(app, "habit.5").waitForExistence(timeout: 10), "The habits are not on the week page")
        XCTAssertTrue(element(app, "habit.5").label.contains("Διάβασμα"), element(app, "habit.5").label)
        XCTAssertTrue(element(app, "habit.1").label.contains("Νερό"), element(app, "habit.1").label)
        save(app, "el-portrait-week-habits")

        // Ticks in the boxes of Monday to Wednesday, over the seven columns at the right.
        for (line, days) in [(1, [0, 1, 2]), (2, [0, 2]), (3, [1])] {
            let frame = element(app, "habit.\(line)").frame
            // 438 canvas units wide, a column every 34.
            let unit = frame.width / 438
            for day in days {
                let center = CGPoint(x: frame.maxX - unit * 34 * (CGFloat(6 - day) + 0.5), y: frame.midY)
                let points = [CGPoint(x: -6, y: 0), CGPoint(x: -2, y: 5), CGPoint(x: 8, y: -8)].map {
                    CGPoint(x: center.x + $0.x * unit, y: center.y + $0.y * unit)
                }
                let path = [(point: points[0], time: 0)] + FingerPath.straight(from: points[0], to: points[1], startingAt: 0, duration: 0.12)
                    + FingerPath.straight(from: points[1], to: points[2], startingAt: 0.14, duration: 0.18)
                try FingerPath.perform(path, liftAt: 0.36)
                settle(0.5)
            }
        }
        settle()
        save(app, "el-portrait-week-habits-ticked")

        // The week before has none; the next one has.
        tap(app, "nav.previous")
        waitForPage(app, "week:2029-03-12")
        XCTAssertFalse(element(app, "habit.1").exists, "Older weeks stay as they were")
        tap(app, "nav.next")
        tap(app, "nav.next")
        waitForPage(app, "week:2029-03-26")
        XCTAssertTrue(element(app, "habit.1").exists)
    }

    @MainActor
    func testHabitsEnglish() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = isPad ? .landscapeLeft : .portrait
        let app = launch(language: "en", region: "US", extraArguments: Self.today + [
            "-DCOpenPage", "week:2029-03-19", "-DCSampleHabits", "YES",
        ])
        waitForOrientation(app, landscape: isPad)
        waitForPage(app, "week:2029-03-19")
        XCTAssertTrue(element(app, "habit.4").exists)
        save(app, isPad ? "en-landscape-week-habits" : "en-portrait-phone-week-habits")
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: - Food

    /// The photos of what she eats: empty, by day, one on the whole screen, deleting it.
    @MainActor
    func testFoodGreek() throws {
        try food(language: "el", region: "GR", label: "Φαγητό", today: "Σήμερα", yesterday: "Χθες")
    }

    @MainActor
    func testFoodEnglish() throws {
        try food(language: "en", region: "US", label: "Food", today: "Today", yesterday: "Yesterday")
    }

    @MainActor
    private func food(language: String, region: String, label: String, today: String, yesterday: String) throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        var app = launch(language: language, region: region, extraArguments: Self.today)
        waitForPage(app, "2029-03")
        save(app, "\(language)-portrait-month-food-button")
        openFood(app, label: label)
        XCTAssertTrue(element(app, "food.empty").waitForExistence(timeout: 10), "The empty food screen did not appear")
        XCTAssertTrue(app.buttons["food.empty.add"].isHittable)
        settle()
        save(app, "\(language)-portrait-food-empty")

        app.terminate()
        app = launch(language: language, region: region, extraArguments: Self.today + ["-DCSampleFood", "YES"])
        waitForPage(app, "2029-03")
        openFood(app, label: label)
        let photos = app.buttons.matching(identifier: "food.cell")
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 10), "The photos did not appear")
        XCTAssertEqual(element(app, "food.day.2029-03-21").label, today)
        XCTAssertEqual(element(app, "food.day.2029-03-20").label, yesterday)
        XCTAssertTrue(app.buttons["food.add"].isHittable)
        settle(2)
        save(app, "\(language)-portrait-food")

        photos.element(boundBy: 0).tap()
        let position = element(app, "food.viewer.position")
        XCTAssertTrue(position.waitForExistence(timeout: 10), "The photo did not open")
        XCTAssertEqual(element(app, "food.viewer.day").label, today)
        settle(1.5)
        save(app, "\(language)-portrait-food-photo")
        tap(app, "food.viewer.delete")
        // The button of the question is found by its identifier, or is the last "Delete".
        var confirm = app.buttons.matching(identifier: "food.confirmDelete").firstMatch
        if !confirm.waitForExistence(timeout: 5) {
            confirm = app.buttons[language == "el" ? "Διαγραφή" : "Delete"].firstMatch
        }
        confirm.tap()
        XCTAssertTrue(wait(position, value: "1/4"), "After deleting: \(String(describing: position.value))")
        tap(app, "food.viewer.close")
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 10))
    }

    // MARK: - Helpers

    /// The iPad's top bar, or the iPhone's Lists tab.
    @MainActor
    private func openFood(_ app: XCUIApplication, label: String) {
        if isPad {
            tapBarButton(app, "nav.food", label: label)
        } else {
            tap(app, "phone.tab.lists")
            tap(app, "phone.lists.food")
        }
    }

    @MainActor
    private func openSettings(_ app: XCUIApplication) {
        if isPad {
            tapBarButton(app, "settings.button", label: "Settings")
        } else {
            // The gear of the lists; on the month page it is inside the … menu.
            tap(app, "phone.tab.lists")
            tap(app, "settings.button")
        }
    }

    @MainActor
    private func turn(_ toggle: XCUIElement, _ value: String) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let turned = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: toggle)
        XCTAssertEqual(XCTWaiter().wait(for: [turned], timeout: 10), .completed, "\(toggle.identifier) is \(String(describing: toggle.value))")
    }

    /// Swipes the list up, then down, until the target can be tapped.
    @MainActor
    private func scroll(_ app: XCUIApplication, to target: XCUIElement) {
        for attempt in 0..<12 where !(target.exists && target.isHittable) {
            if attempt < 6 { app.swipeUp() } else { app.swipeDown() }
            settle(0.4)
        }
        XCTAssertTrue(target.exists && target.isHittable, "Not found after scrolling: \(target)")
    }

    @MainActor
    private func wait(_ element: XCUIElement, label: String, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    private func wait(_ element: XCUIElement, value: String, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
