#if DEBUG
import Foundation
import PencilKit
import PlannerCore
import UIKit

/// `-DCStory <path>`: the made-up planner of the App Store screenshots (March 2027; with
/// `-DCToday 2027-03-10`), read from a file of the UI tests (`UITests/Story`, written by
/// `scripts/design/make_story.py`). Its files are put in the app's own folders before
/// anything is loaded, so the app then opens them like any others. Debug builds only:
/// nothing of it ships.
struct Story: Decodable {
    struct Event: Decodable {
        var title: String
        /// Days of March 2027.
        var first: Int
        var last: Int
        /// "9:30", or nothing for a whole day.
        var time: String?
        var minutes: Int
    }

    struct Item: Decodable {
        var text: String
        var done: Bool
        var line: Int
    }

    struct Friend: Decodable {
        var name: String
        var day: Int
    }

    struct Page: Decodable {
        var title: String
        var day: Int?
        var paper: PaperStyle
    }

    struct Stroke: Decodable {
        /// RRGGBB.
        var c: String
        var w: CGFloat
        /// Drawn with the highlighter.
        var m: Bool
        /// x, y, x, y… in canvas units.
        var p: [CGFloat]
    }

    var events: [Event]
    var todos: [Item]
    var toBuy: [Item]
    var birthdays: [Friend]
    var journal: [Page]
    var ink: [String: [Stroke]]

    static let month = YearMonth(year: 2027, month: 3)
    static let sketchID = UUID(uuidString: "5E7C0000-0000-4000-8000-000000000001") ?? UUID()

    static let current: Story? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-DCStory"), index + 1 < arguments.count else { return nil }
        do {
            return try JSONDecoder().decode(Story.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[index + 1])))
        } catch {
            AppLog.error("Could not read the story", error)
            return nil
        }
    }()

    /// Called at launch, after the reset and before the ink and the lists are loaded.
    @MainActor
    static func seedIfRequested() {
        guard let story = current else { return }
        do {
            try story.seed(URL.applicationSupportDirectory)
            AppLog.info("Story added")
        } catch {
            AppLog.error("Could not add the story", error)
        }
    }

    @MainActor
    private func seed(_ root: URL) throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func day(_ day: Int) -> PlannerDate { PlannerDate(year: Self.month.year, month: Self.month.month, day: day) }
        func items(_ list: [Item], month: YearMonth?) -> [ListItem] {
            list.enumerated().map { index, item in
                ListItem(text: item.text, done: item.done, line: item.line, month: month, created: start.addingTimeInterval(TimeInterval(index)))
            }
        }
        try write(JSONFileStore<ListFile>.encode(ListFile(items: items(todos, month: Self.month))), to: "Lists/\(ListFile.todoFileName)", in: root)
        try write(JSONFileStore<ListFile>.encode(ListFile(items: items(toBuy, month: nil))), to: "Lists/\(ListFile.toBuyFileName)", in: root)

        let friends = birthdays.map { Birthday(name: $0.name, month: Self.month.month, day: $0.day, modified: start) }
        try write(BirthdayFile(birthdays: friends).encoded(), to: "Lists/\(LocalBirthdayStore.fileName)", in: root)

        let pages = journal.enumerated().map { index, page in
            JournalPage(title: page.title, date: page.day.map(day), paper: page.paper, created: start, position: Double(index + 1))
        }
        try write(JSONFileStore<JournalFile>.encode(JournalFile(pages: pages)), to: "Lists/\(JournalFile.fileName)", in: root)
        let sketch = Sketch(id: Self.sketchID, created: start, day: day(20))
        try write(JSONFileStore<SketchFile>.encode(SketchFile(sketches: [sketch])), to: "Lists/\(SketchFile.fileName)", in: root)

        try addInk("month", to: .month(Self.month), in: root)
        try addInk("week", to: .week(PlannerWeek(containing: day(10), firstWeekday: .monday)), in: root)
        try addInk("tobuy", to: .toBuy, in: root)
        try addInk("sketch", to: sketch.page, in: root)
        for (index, page) in pages.enumerated() {
            try addInk(index == 0 ? "journal" : "journal\(index + 1)", to: page.page, in: root)
        }
    }

    @MainActor
    private func addInk(_ name: String, to page: PlannerPage, in root: URL) throws {
        guard let strokes = ink[name] else { return }
        let drawing = PKDrawing(strokes: strokes.map(Self.stroke))
        let content = PlannerPageContent(
            page: page, today: PlannerDate(year: Self.month.year, month: Self.month.month, day: 10),
            locale: AppLocale.current, month: Self.month
        )
        let metadata = PageMetadata(
            page: page, layout: content.layout, strokeCount: drawing.strokes.count,
            modified: Date(timeIntervalSince1970: 1_800_000_000), writtenBy: "story"
        )
        try write(PageFile(metadata: metadata, drawing: drawing.dataRepresentation()).encoded(), to: SyncPath(page: page).path, in: root)
    }

    /// The line with the pressure of a hand: a little lighter at its ends and never quite
    /// even. Dots and short marks keep their width (PencilKit's pen fades thin ones away).
    private static func stroke(_ stroke: Stroke) -> PKStroke {
        let count = stroke.p.count / 2
        let points = (0..<count).map { index in
            let end = min(index, count - 1 - index)
            let taper: CGFloat = stroke.m || end > 1 || count < 8 ? 1 : (end == 0 ? 0.84 : 0.93)
            let press: CGFloat = stroke.m ? 1 : 1 + 0.07 * sin(CGFloat(index) * 0.45)
            let width = stroke.w * taper * press
            return PKStrokePoint(
                location: CGPoint(x: stroke.p[2 * index], y: stroke.p[2 * index + 1]), timeOffset: TimeInterval(index) * 0.008,
                size: CGSize(width: width, height: width), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2
            )
        }
        let path = PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSince1970: 1_800_000_000))
        return PKStroke(ink: PKInk(stroke.m ? .marker : .pen, color: color(stroke.c, alpha: stroke.m ? 0.35 : 1)), path: path)
    }

    private static func color(_ hex: String, alpha: CGFloat) -> UIColor {
        let value = Int(hex, radix: 16) ?? 0
        return UIColor(
            red: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255, alpha: alpha
        )
    }

    private func write(_ data: Data, to path: String, in root: URL) throws {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
#endif
