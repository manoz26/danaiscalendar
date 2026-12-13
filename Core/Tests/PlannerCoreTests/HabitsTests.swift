import CoreGraphics
import Foundation
import Testing
@testable import PlannerCore

@Suite("Habits")
struct HabitsTests {
    private let week = PlannerWeek(start: PlannerDate(year: 2026, month: 12, day: 14))
    private let usual = ["Νερό", "Πρωινό", "Χωρίς σως", "Ύπνος"]
    private let greek = Locale(identifier: "el_GR")

    private func template(_ habits: [String], today: PlannerDate? = nil) -> PageTemplate {
        WeekPageTemplate.make(
            week: week, locale: greek, labels: WeekPageLabels(week: "Εβδομάδα", notes: "Σημειώσεις", habits: "Συνήθειες"),
            month: YearMonth(year: 2026, month: 12), today: today, habits: habits
        )
    }

    private func texts(_ template: PageTemplate) -> [TemplateText] {
        template.shapes.compactMap { if case .text(let text) = $0 { text } else { nil } }
    }

    private func boxes(_ template: PageTemplate) -> [CGRect] {
        template.shapes.compactMap { shape in
            if case .rect(let rect, _, _, _, _) = shape, rect.width == HabitGrid.boxSize { rect } else { nil }
        }
    }

    @Test func printedOnlyWhenOnAndFromItsFirstWeek() {
        var settings = HabitSettings()
        #expect(settings.printed(on: week, usual: usual).isEmpty)
        settings = HabitSettings(on: true, since: week.start)
        #expect(settings.printed(on: week, usual: usual) == usual)
        #expect(settings.printed(on: PlannerWeek(start: week.start.adding(days: 7)), usual: usual) == usual)
        // Older weeks keep their notes as they were written.
        #expect(settings.printed(on: PlannerWeek(start: week.start.adding(days: -7)), usual: usual).isEmpty)
        // A week that starts on Sunday and holds that day.
        #expect(settings.printed(on: PlannerWeek(start: week.start.adding(days: -1)), usual: usual) == usual)
        settings.names = ["Βιταμίνη"]
        #expect(settings.printed(on: week, usual: usual) == ["Βιταμίνη"])
    }

    @Test func namesAreCleanAndFew() {
        #expect(HabitSettings.valid(["  Νερό ", "", "a\nb", "   "]) == ["Νερό", "a b"])
        #expect(HabitSettings.valid(Array(repeating: "x", count: 9)).count == HabitSettings.maxCount)
        #expect(HabitSettings.valid([String(repeating: "α", count: 90)]).first?.count == HabitSettings.maxLength)
    }

    @Test func theyAreSettingsLikeTheOthers() throws {
        var file = SettingsFile()
        #expect(PlannerSettings(file: file).habits == HabitSettings())
        let habits = HabitSettings(on: true, since: week.start, names: ["Νερό", "Διάβασμα"])
        file.set(.habits, to: habits, at: Date(timeIntervalSince1970: 1_900_000_000))
        let loaded = try JSONFileStore<SettingsFile>.decode(JSONFileStore<SettingsFile>.encode(file))
        #expect(PlannerSettings(file: loaded).habits == habits)
        // From a newer app, with something odd in it.
        let odd = try JSONDecoder().decode(HabitSettings.self, from: Data(#"{"on":true,"since":"soon","names":7,"color":"red"}"#.utf8))
        #expect(odd == HabitSettings(on: true))
    }

    @Test func theGridIsTheLastLinesOfTheNotes() throws {
        let layout = WeekPageLayout(week: week)
        for count in 1...HabitSettings.maxCount {
            let grid = try #require(layout.habitGrid(count: count))
            #expect(grid.rows.count == count)
            #expect(Array(layout.notes.lines.suffix(count + 1)) == [grid.header] + grid.rows.map(\.frame))
            #expect(layout.notes.frame.insetBy(dx: -0.01, dy: -0.01).contains(grid.frame))
            // A line at least is left to write on.
            #expect(grid.frame.minY >= layout.notes.ruleY + WeekPageLayout.lineHeight)
            for row in grid.rows {
                #expect(row.boxes.count == 7)
                #expect(row.boxes.allSatisfy { row.frame.contains($0) })
                #expect(row.name.maxX <= row.boxes[0].minX)
                for (day, box) in row.boxes.enumerated() {
                    #expect(abs(box.midX - grid.columnCenter(day)) < 0.001)
                }
                for (left, right) in zip(row.boxes, row.boxes.dropFirst()) {
                    #expect(right.minX - left.maxX >= 10)
                }
            }
        }
        #expect(layout.habitGrid(count: 0) == nil)
        #expect(layout.habitGrid(count: 8) == nil)
    }

    @Test func aWeekWithoutHabitsIsAsBefore() {
        let plain = WeekPageTemplate.make(
            week: week, locale: greek, labels: WeekPageLabels(week: "Εβδομάδα", notes: "Σημειώσεις"), month: YearMonth(year: 2026, month: 12)
        )
        #expect(template([]) == plain)
        #expect(!plain.regions.contains { $0.id == .section(.habits) })
        #expect(boxes(plain).isEmpty)
    }

    @Test func printsTheNamesTheDaysAndABoxForEach() throws {
        // Wednesday.
        let page = template(usual, today: PlannerDate(year: 2026, month: 12, day: 16))
        let strings = texts(page).map(\.string)
        #expect(strings.contains("ΣΥΝΗΘΕΙΕΣ"))
        #expect(usual.allSatisfy(strings.contains))
        #expect(boxes(page).count == usual.count * 7)
        let grid = try #require(WeekPageLayout(week: week).habitGrid(count: usual.count))
        let days = texts(page).filter { $0.size == HabitPrinter.daySize && grid.header.contains($0.anchor) }
        #expect(days.count == 7)
        #expect(days.filter { $0.font == .bold }.count == 1)
        let today = try #require(days.first { $0.font == .bold })
        #expect(abs(today.anchor.x - grid.columnCenter(2)) < 1)
        // Its own named area, the smallest there.
        #expect(InkAnchor.region(at: CGPoint(x: grid.frame.midX, y: grid.frame.midY), in: page) == .section(.habits))
        let notes = WeekPageLayout(week: week).notes
        #expect(InkAnchor.region(at: CGPoint(x: notes.lines[0].midX, y: notes.lines[0].midY), in: page) == .section(.weekNotes))
        // The days and their lines are untouched.
        #expect(template([]).regions == page.regions.filter { $0.id != .section(.habits) })
    }

    @Test func aLongNameIsCutBeforeTheBoxes() throws {
        let long = "Διάβασμα πριν κοιμηθώ χωρίς κινητό"
        let grid = try #require(WeekPageLayout(week: week).habitGrid(count: 1))
        let name = try #require(texts(template([long])).first { $0.string.hasPrefix("Διάβασμα") })
        #expect(name.string.hasSuffix("…"))
        #expect(name.anchor.x + TemplateRenderer.width(of: name) <= grid.rows[0].boxes[0].minX)
    }
}
