import CoreGraphics
import Foundation
import Testing
@testable import PlannerCore

private let march = YearMonth(year: 2029, month: 3)
private let wednesday21 = PlannerDate(year: 2029, month: 3, day: 21)

/// A stroke's bounds moved from one layout of a page to another (`nil`: it stays).
private func moved(_ bounds: CGRect, on page: PlannerPage, from old: PageLayoutStamp, to new: PageLayoutStamp) -> CGRect? {
    guard let transforms = old.migration(to: new, page: page, strokeBounds: [bounds]), let transform = transforms[0] else { return nil }
    return bounds.applying(transform)
}

@Suite("First day of the week (prompt 9)")
struct WeekStartTests {
    private let monday = PageLayoutStamp.current(for: .month(march), firstWeekday: .monday)
    private let sunday = PageLayoutStamp.current(for: .month(march), firstWeekday: .sunday)

    @Test func theSettingSurvivesItsFileAndMondayIsTheDefault() throws {
        #expect(PlannerSettings(file: SettingsFile()).firstWeekday == .monday)
        var file = SettingsFile()
        file.set(.firstWeekday, to: Weekday.sunday.key, at: Date(timeIntervalSince1970: 10))
        let loaded = try JSONFileStore<SettingsFile>.decode(try JSONFileStore<SettingsFile>.encode(file))
        #expect(PlannerSettings(file: loaded).firstWeekday == .sunday)
        // A day this version does not know: Monday.
        file.set(.firstWeekday, to: "someday", at: Date(timeIntervalSince1970: 20))
        #expect(PlannerSettings(file: file).firstWeekday == .monday)
    }

    @Test func theNewerChoiceWinsOnEveryDevice() {
        var ipad = SettingsFile()
        ipad.set(.firstWeekday, to: Weekday.sunday.key, at: Date(timeIntervalSince1970: 30))
        var iphone = SettingsFile()
        iphone.set(.firstWeekday, to: Weekday.monday.key, at: Date(timeIntervalSince1970: 20))
        #expect(PlannerSettings(file: SettingsFile.merged(ipad, iphone)).firstWeekday == .sunday)
        #expect(PlannerSettings(file: SettingsFile.merged(iphone, ipad)).firstWeekday == .sunday)
    }

    @Test func monthInkMovesWithItsDayAndComesBack() throws {
        let before = try #require(MonthPageLayout(month: march, firstWeekday: .monday).cell(for: wednesday21)).frame
        let after = try #require(MonthPageLayout(month: march, firstWeekday: .sunday).cell(for: wednesday21)).frame
        #expect(before != after)
        let note = CGRect(x: before.minX + 12, y: before.minY + 40, width: 50, height: 18)
        let there = try #require(moved(note, on: .month(march), from: monday, to: sunday))
        #expect(after.contains(there), "\(there) not in the 21st at \(after)")
        let back = try #require(moved(there, on: .month(march), from: sunday, to: monday))
        #expect(abs(back.minX - note.minX) < 0.001 && abs(back.minY - note.minY) < 0.001)
        #expect(abs(back.width - note.width) < 0.001)
    }

    @Test func inkOnAWeekdayNameFollowsIt() throws {
        let old = try #require(MonthPageLayout(month: march, firstWeekday: .monday).weekdays.first { $0.weekday == .sunday }).frame
        let new = try #require(MonthPageLayout(month: march, firstWeekday: .sunday).weekdays.first { $0.weekday == .sunday }).frame
        let tick = CGRect(x: old.midX - 4, y: old.midY - 4, width: 8, height: 8)
        let result = try #require(moved(tick, on: .month(march), from: monday, to: sunday))
        #expect(new.contains(CGPoint(x: result.midX, y: result.midY)))
    }

    @Test func boxesAndListsStayWhereTheyAre() {
        let memo = MonthPageLayout(month: march).memo.frame
        let note = CGRect(x: memo.minX + 30, y: memo.minY + 30, width: 200, height: 20)
        #expect(moved(note, on: .month(march), from: monday, to: sunday) == nil)
    }

    @Test func yearInkMovesWithItsDay() throws {
        let old = PageLayoutStamp.current(for: .year(2029), firstWeekday: .monday)
        let new = PageLayoutStamp.current(for: .year(2029), firstWeekday: .sunday)
        func cell(_ first: Weekday) -> CGRect? {
            YearPageLayout(year: 2029, firstWeekday: first).miniMonth(3).weeks.joined().first { $0.day.date == wednesday21 }?.frame
        }
        let before = try #require(cell(.monday))
        let after = try #require(cell(.sunday))
        #expect(before != after)
        let circle = before.insetBy(dx: 4, dy: 3)
        let result = try #require(moved(circle, on: .year(2029), from: old, to: new))
        #expect(after.contains(CGPoint(x: result.midX, y: result.midY)))
        // The notes under the small month stay.
        let notes = YearPageLayout(year: 2029).miniMonth(3).notes
        #expect(moved(notes.insetBy(dx: 20, dy: 20), on: .year(2029), from: old, to: new) == nil)
    }

    @Test func pagesWithoutDaysDoNotChange() {
        for page in [PlannerPage.toBuy, .journal(UUID()), .sketch(UUID()), .week(PlannerWeek(start: PlannerDate(year: 2029, month: 3, day: 19)))] {
            #expect(PageLayoutStamp.current(for: page, firstWeekday: .monday) == PageLayoutStamp.current(for: page, firstWeekday: .sunday))
        }
        #expect(PageLayoutStamp.current(for: .year(2029), firstWeekday: .monday) != PageLayoutStamp.current(for: .year(2029), firstWeekday: .sunday))
        #expect(monday != sunday)
    }

    @Test func weeksStartOnTheChosenDay() {
        let weeks = PlannerWeek.weeks(of: march, firstWeekday: .sunday)
        #expect(weeks.allSatisfy { $0.start.weekday == .sunday })
        #expect(weeks.first?.start == PlannerDate(year: 2029, month: 2, day: 25))
        // The week of the 21st: Sunday 18 – Saturday 24, ISO week 12 (shares six days with it).
        let week = PlannerWeek(containing: wednesday21, firstWeekday: .sunday)
        #expect(week.start == PlannerDate(year: 2029, month: 3, day: 18))
        #expect(week.number == PlannerWeek(containing: wednesday21).number)
    }
}
