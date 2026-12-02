import Foundation

// MARK: - What the app leaves for the widget

/// What the home screen widget shows (prompt 9): the events of the next days and the open
/// typed things to buy. The app writes it to the App Group container
/// (`group.com.manoz26.danaiscalendar/widget.json`) whenever they change; the widget reads it.
/// Event titles and items are hers: the file stays on the device and is never logged.
public struct WidgetSnapshot: VersionedFile, Equatable {
    public static let currentVersion = 1
    public static let fileName = "widget.json"
    /// How many days of events the file holds, from the day it was written: enough for a
    /// widget that is not refreshed for a while (the app is not opened).
    public static let days = 7

    public var version: Int
    /// The first day of `events`.
    public var from: PlannerDate
    /// The events of the shown calendars (Settings → Calendars) from `from` for `days` days.
    public var events: [WidgetEvent]
    /// The app may read the Apple Calendar.
    public var calendarAllowed: Bool
    /// The calendars she turned off: a widget that reads the calendars itself skips them.
    public var hiddenCalendars: [String]
    /// The open (not ticked) typed things to buy, in the order of the iPhone's list.
    public var toBuy: [String]

    public init(
        from: PlannerDate, events: [WidgetEvent] = [], calendarAllowed: Bool = false,
        hiddenCalendars: [String] = [], toBuy: [String] = []
    ) {
        version = Self.currentVersion
        self.from = from
        self.events = events
        self.calendarAllowed = calendarAllowed
        self.hiddenCalendars = hiddenCalendars.sorted()
        self.toBuy = toBuy
    }

    /// The open things to buy of a typed list, as the iPhone orders them.
    public static func openItems(_ items: [ListItem]) -> [String] {
        TypedLists.openThenTicked(items).open.map(\.trimmedText).filter { !$0.isEmpty }
    }
}

/// An event as the widget needs it: no ids, repeats or reminders.
public struct WidgetEvent: Codable, Sendable, Hashable {
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var calendarID: String

    public init(title: String, start: Date, end: Date, isAllDay: Bool = false, calendarID: String = "") {
        self.title = title
        self.start = start
        self.end = max(start, end)
        self.isAllDay = isAllDay
        self.calendarID = calendarID
    }

    public init(_ event: CalendarEvent) {
        self.init(title: event.trimmedTitle, start: event.start, end: event.end, isAllDay: event.isAllDay, calendarID: event.calendarID)
    }

    /// As a calendar event, to be ordered and printed like the app's (`EventLayout`).
    public var event: CalendarEvent {
        CalendarEvent(
            eventID: "\(title)|\(start.timeIntervalSince1970)", title: title, start: start, end: end,
            isAllDay: isAllDay, calendarID: calendarID, canEdit: false
        )
    }
}

// MARK: - What the widget shows at one moment

/// One moment of the widget: the day, its events still to come, the open things to buy.
public struct WidgetDay: Sendable, Equatable {
    public var day: PlannerDate
    /// The day's events in the order of its list (long ones first, then by time); timed
    /// events that have ended are gone.
    public var events: [CalendarEvent]
    public var calendarAllowed: Bool
    public var toBuy: [String]

    public init(day: PlannerDate, events: [CalendarEvent], calendarAllowed: Bool, toBuy: [String]) {
        self.day = day
        self.events = events
        self.calendarAllowed = calendarAllowed
        self.toBuy = toBuy
    }

    /// The widget at `now`, from all the events it knows.
    public static func at(
        _ now: Date, events: [CalendarEvent], calendarAllowed: Bool, toBuy: [String], calendar: Calendar
    ) -> WidgetDay {
        let day = PlannerDate(date: now, calendar: calendar)
        let shown = EventLayout.list(events, on: day, calendar: calendar).filter { $0.isLong || $0.end > now }
        return WidgetDay(day: day, events: shown, calendarAllowed: calendarAllowed, toBuy: toBuy)
    }

    /// When the widget changes by itself, from `now` on: when each timed event of today
    /// ends (it leaves the list), and at the next two midnights (a new day). `now` first.
    public static func changes(after now: Date, events: [CalendarEvent], calendar: Calendar) -> [Date] {
        let today = PlannerDate(date: now, calendar: calendar)
        let midnight = today.adding(days: 1).midnight(in: calendar)
        let ends = EventLayout.list(events, on: today, calendar: calendar)
            .filter { !$0.isLong && $0.end > now && $0.end < midnight }
            .map(\.end)
        let later = Set(ends + [midnight, today.adding(days: 2).midnight(in: calendar)]).sorted()
        return [now] + later
    }
}
