import Foundation
import Testing
@testable import PlannerCore

@Suite("Widget (prompt 9)")
struct WidgetTests {
    private let athens = SampleEvents.athens
    private let march5 = PlannerDate(year: 2029, month: 3, day: 5)

    @Test func theSnapshotSurvivesItsFile() throws {
        let snapshot = WidgetSnapshot(
            from: march5,
            events: [WidgetEvent(SampleEvents.timed("Dentist", day: 5, 9, 30)), WidgetEvent(SampleEvents.allDay("Holiday", from: 12, to: 12))],
            calendarAllowed: true, hiddenCalendars: ["work", "holidays"], toBuy: ["Milk", "Bread"]
        )
        let data = try JSONFileStore<WidgetSnapshot>.encode(snapshot)
        let read = try JSONFileStore<WidgetSnapshot>.decode(data)
        #expect(read == snapshot)
        #expect(read.hiddenCalendars == ["holidays", "work"])
        // The same snapshot always gives the same bytes (the app writes only what changed).
        #expect(try JSONFileStore<WidgetSnapshot>.encode(read) == data)
    }

    @Test func eventsComeBackAsTheyWere() {
        let dentist = SampleEvents.timed("  Dentist\nat 9 ", day: 5, 9, 30)
        let back = WidgetEvent(dentist).event
        #expect(back.title == "Dentist at 9")
        #expect(back.start == dentist.start && back.end == dentist.end)
        #expect(back.isAllDay == dentist.isAllDay && back.calendarID == dentist.calendarID)
    }

    @Test func onlyOpenThingsToBuyInTheIPhonesOrder() {
        let items = [
            ListItem(text: "Bread", line: 1, created: Date(timeIntervalSince1970: 10), position: 2),
            ListItem(text: "Milk", done: true, line: 2, created: Date(timeIntervalSince1970: 20)),
            ListItem(text: "Apples", line: 3, created: Date(timeIntervalSince1970: 30), position: 1),
            ListItem(text: "   ", line: 4, created: Date(timeIntervalSince1970: 40)),
        ]
        #expect(WidgetSnapshot.openItems(items) == ["Apples", "Bread"])
    }

    @Test func todayLongEventsFirstAndWhatEndedIsGone() {
        let events = SampleEvents.march(greek: false)
        // 5 March, 12:00: the dentist (9:30–10:30) is over, lunch at 13:00 is not.
        let noon = WidgetDay.at(SampleEvents.date(5, 12), events: events, calendarAllowed: true, toBuy: [], calendar: athens)
        #expect(noon.day == march5)
        #expect(noon.events.map(\.title) == ["Lunch with Eleni"])
        // 15 March: the trip to Crete (14–17) all day long.
        let trip = WidgetDay.at(SampleEvents.date(15, 23, 30), events: events, calendarAllowed: true, toBuy: [], calendar: athens)
        #expect(trip.events.first?.title == "Trip to Crete")
        // 25 March: two all-day events, the longer first, then nothing timed.
        let holidays = WidgetDay.at(SampleEvents.date(25, 8), events: events, calendarAllowed: true, toBuy: [], calendar: athens)
        #expect(holidays.events.map(\.title) == ["Easter holidays", "Independence Day"])
    }

    @Test func theWidgetChangesWhenAnEventEndsAndAtMidnight() {
        let events = SampleEvents.march(greek: false)
        let now = SampleEvents.date(5, 9, 45)
        let changes = WidgetDay.changes(after: now, events: events, calendar: athens)
        #expect(changes == [
            now,
            SampleEvents.date(5, 10, 30), // the dentist ends
            SampleEvents.date(5, 14), // lunch ends
            SampleEvents.date(6), // a new day
            SampleEvents.date(7),
        ])
        // A day without events: only the midnights.
        let quiet = SampleEvents.date(3, 15)
        #expect(WidgetDay.changes(after: quiet, events: events, calendar: athens) == [quiet, SampleEvents.date(4), SampleEvents.date(5)])
    }
}
