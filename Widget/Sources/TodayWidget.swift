import EventKit
import PlannerCore
import SwiftUI
import WidgetKit

/// The app's widgets: one, "Today" (prompt 9).
@main
struct DanaisCalendarWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
    }
}

/// Today's events and the open things to buy, on the home screen of the iPhone and iPad.
struct TodayWidget: Widget {
    static let kind = "TodayWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: TodayProvider()) { entry in
            TodayEntryView(entry: entry)
                .containerBackground(Color.white, for: .widget)
        }
        .configurationDisplayName(Text("Today"))
        .description(Text("Today's events and the things to buy."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    let day: WidgetDay
}

struct TodayEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    var body: some View {
        TodayWidgetView(day: entry.day, family: family, locale: AppLocale.current, clock: .current)
    }
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayData.sample(now: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        // In the widget gallery before the app ever wrote anything: made-up content.
        if context.isPreview, TodayData.snapshot() == nil {
            completion(TodayData.sample(now: Date()))
        } else {
            completion(TodayData.entries(now: Date())[0])
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        // The app asks for a new timeline whenever its events or things to buy change.
        completion(Timeline(entries: TodayData.entries(now: Date()), policy: .atEnd))
    }
}

/// What the widget reads: the file the app leaves in the App Group, and the calendars
/// themselves when the app may read them (the widget has the app's access), so that an
/// event added in Apple Calendar shows up without opening the app.
enum TodayData {
    static let appGroup = "group.com.manoz26.danaiscalendar"

    static func snapshot() -> WidgetSnapshot? {
        guard let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else { return nil }
        return try? JSONFileStore<WidgetSnapshot>(folder: folder, fileName: WidgetSnapshot.fileName).load()
    }

    /// The widget from `now` until the day after tomorrow: one entry for every change.
    static func entries(now: Date) -> [TodayEntry] {
        let calendar = PlannerLocale.calendar(locale: AppLocale.current)
        let snapshot = snapshot()
        let live = liveEvents(now: now, calendar: calendar, hidden: Set(snapshot?.hiddenCalendars ?? []))
        let events = live ?? snapshot?.events.map(\.event) ?? []
        let allowed = live != nil || snapshot?.calendarAllowed == true
        let toBuy = snapshot?.toBuy ?? []
        return WidgetDay.changes(after: now, events: events, calendar: calendar).map { date in
            TodayEntry(date: date, day: WidgetDay.at(date, events: events, calendarAllowed: allowed, toBuy: toBuy, calendar: calendar))
        }
    }

    /// The events of the next three days from the calendars she shows in the app, or `nil`
    /// when the calendars cannot be read here.
    private static func liveEvents(now: Date, calendar: Calendar, hidden: Set<String>) -> [CalendarEvent]? {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return nil }
        let store = EKEventStore()
        let today = PlannerDate(date: now, calendar: calendar)
        let predicate = store.predicateForEvents(
            withStart: today.midnight(in: calendar), end: today.adding(days: 3).midnight(in: calendar), calendars: nil
        )
        return store.events(matching: predicate)
            .filter { !hidden.contains($0.calendar?.calendarIdentifier ?? "") }
            .map { event in
                WidgetEvent(
                    title: event.title ?? "", start: event.startDate, end: event.endDate ?? event.startDate,
                    isAllDay: event.isAllDay, calendarID: event.calendar?.calendarIdentifier ?? ""
                ).event
            }
    }

    /// Made-up content for the widget gallery.
    static func sample(now: Date) -> TodayEntry {
        let calendar = PlannerLocale.calendar(locale: AppLocale.current)
        let today = PlannerDate(date: now, calendar: calendar)
        func at(_ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: today.year, month: today.month, day: today.day, hour: hour, minute: minute)) ?? now
        }
        let events = [
            WidgetEvent(title: String(localized: "Dentist", comment: "Widget gallery: a made-up event."), start: at(9, 30), end: at(10, 30)),
            WidgetEvent(title: String(localized: "Lunch with Eleni", comment: "Widget gallery: a made-up event."), start: at(13), end: at(14)),
            WidgetEvent(title: String(localized: "Yoga", comment: "Widget gallery: a made-up event."), start: at(18), end: at(19)),
        ].map(\.event)
        let toBuy = [
            String(localized: "Milk", comment: "Widget gallery: a made-up thing to buy."),
            String(localized: "Bread", comment: "Widget gallery: a made-up thing to buy."),
            String(localized: "Apples", comment: "Widget gallery: a made-up thing to buy."),
        ]
        return TodayEntry(date: now, day: WidgetDay(day: today, events: events, calendarAllowed: true, toBuy: toBuy))
    }
}
