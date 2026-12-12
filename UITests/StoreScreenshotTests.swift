import XCTest

/// The App Store screenshots (prompt 11): a made-up March 2027 (`Story`, written by
/// `scripts/design/make_story.py`) on the iPad and the iPhone, in Greek and English.
/// `scripts/design/make_store_images.py` adds the titles. Named `<device>-<language>-store-<n>-<screen>`.
final class StoreScreenshotTests: XCTestCase {
    private static let sketch = "sketch:5E7C0000-0000-4000-8000-000000000001"

    @MainActor
    func testStoreGreek() throws {
        try capture(language: "el", region: "GR")
    }

    @MainActor
    func testStoreEnglish() throws {
        try capture(language: "en", region: "US")
    }

    @MainActor
    private func capture(language: String, region: String) throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let story = try XCTUnwrap(Bundle(for: Self.self).path(forResource: "story-\(language)", ofType: "json"), "The story is not in the test bundle")

        func open(_ arguments: [String]) -> XCUIApplication {
            let app = launch(language: language, region: region, extraArguments: ["-DCStory", story, "-DCToday", "2027-03-10"] + arguments)
            waitForOrientation(app, landscape: false)
            settle(2)
            return app
        }

        if isPad {
            for (name, page, title) in [
                ("1-month", "month:2027-03", "2027-03"), ("2-week", "week:2027-03-08", nil), ("3-journal", "journal", nil),
                ("4-sketch", Self.sketch, nil), ("5-year", "year:2027", "2027"), ("6-tobuy", "tobuy", nil),
            ] as [(String, String, String?)] {
                let app = open(["-DCOpenPage", page])
                if let title {
                    waitForPage(app, title)
                } else {
                    XCTAssertTrue(element(app, "page.title").waitForExistence(timeout: 20), "\(name) did not open")
                    settle()
                }
                save(app, "\(language)-store-\(name)")
            }
        } else {
            for (name, tab) in [("1-month", "month"), ("2-today", "today"), ("3-lists", "lists"), ("4-journal", "journal")] {
                let app = open(["-DCPhoneTab", tab])
                save(app, "\(language)-store-\(name)")
            }
        }
    }
}
