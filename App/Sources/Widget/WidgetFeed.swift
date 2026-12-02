import Foundation
import PlannerCore
import SwiftUI
import WidgetKit

/// Leaves the widget what it shows (prompt 9): the events of the next days from the shown
/// calendars and the open typed things to buy, in `widget.json` of the App Group container,
/// and asks the widget to read it again. Written only when something changed, off the main
/// thread. The widget also reads the calendars itself when it can (`TodayData`).
@MainActor
@Observable
final class WidgetFeed {
    static let appGroup = "group.com.manoz26.danaiscalendar"

    /// The last snapshot (also when the App Group cannot be written, e.g. an unsigned test build).
    private(set) var snapshot: WidgetSnapshot?

    @ObservationIgnored private var written: Data?
    @ObservationIgnored private var warned = false
    @ObservationIgnored private let queue = DispatchQueue(label: "DanaisCalendar.Widget", qos: .utility)

    func update(calendar: CalendarBook, lists: ListBook, now: Date = AppClock.now) {
        let planner = PlannerLocale.calendar(locale: AppLocale.current)
        let today = PlannerDate(date: now, calendar: planner)
        let events = calendar.events(from: today, through: today.adding(days: WidgetSnapshot.days - 1))
            .map { WidgetEvent($0) }
            .sorted { ($0.start, $0.end, $0.title) < ($1.start, $1.end, $1.title) }
        let new = WidgetSnapshot(
            from: today, events: events, calendarAllowed: calendar.isAllowed,
            hiddenCalendars: Array(calendar.hiddenCalendars), toBuy: WidgetSnapshot.openItems(lists.toBuy)
        )
        if new != snapshot {
            snapshot = new
        }
        guard let data = try? JSONFileStore<WidgetSnapshot>.encode(new), data != written else { return }
        written = data
        guard let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroup) else {
            if !warned {
                warned = true
                AppLog.warning("Widget: no App Group container, nothing written")
            }
            return
        }
        let store = JSONFileStore<WidgetSnapshot>(folder: folder, fileName: WidgetSnapshot.fileName)
        let counts = "\(new.events.count) events, \(new.toBuy.count) to buy"
        queue.async {
            do {
                try store.save(new)
                DispatchQueue.main.async {
                    WidgetCenter.shared.reloadAllTimelines()
                }
            } catch {
                AppLog.error("Widget: could not write its file (\(counts))", error)
            }
        }
    }
}

/// Keeps the widget's file up to date: when the calendars or the things to buy change, when
/// the day changes, and when the app goes to the background.
struct WidgetFeedUpdates: ViewModifier {
    let feed: WidgetFeed
    let calendar: CalendarBook
    let lists: ListBook

    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onChange(of: calendar.revision, initial: true) { update() }
            .onChange(of: calendar.access) { update() }
            .onChange(of: lists.toBuy) { update() }
            .onChange(of: scenePhase) { update() }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in update() }
            #if DEBUG
            .overlay(alignment: .bottomLeading) {
                // What the widget would show, for the UI tests.
                Text(verbatim: feed.snapshot.map { "events \($0.events.count), tobuy \($0.toBuy.count), allowed \($0.calendarAllowed)" } ?? "none")
                    .font(.system(size: 2))
                    .foregroundStyle(.clear)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("debug.widget")
            }
            #endif
    }

    private func update() {
        feed.update(calendar: calendar, lists: lists)
    }
}

#if DEBUG
/// `-DCWidgetPreview YES` (UI tests): the widget in its three sizes, as on a home screen,
/// with what the app gives it now, and the same day without events and without the calendar.
struct WidgetPreviewScreen: View {
    let feed: WidgetFeed

    var body: some View {
        let locale = AppLocale.current
        let clock = EventClock.current
        let calendar = PlannerLocale.calendar(locale: locale)
        let now = AppClock.now
        let snapshot = feed.snapshot
        let day = WidgetDay.at(
            now, events: snapshot?.events.map(\.event) ?? [], calendarAllowed: snapshot?.calendarAllowed ?? false,
            toBuy: snapshot?.toBuy ?? [], calendar: calendar
        )
        let quiet = WidgetDay(day: day.day, events: [], calendarAllowed: true, toBuy: [])
        let noCalendar = WidgetDay(day: day.day, events: [], calendarAllowed: false, toBuy: day.toBuy)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 20) {
                    tile(day, .systemSmall, "widget.small", locale: locale, clock: clock)
                    tile(quiet, .systemSmall, "widget.small.empty", locale: locale, clock: clock)
                }
                tile(day, .systemMedium, "widget.medium", locale: locale, clock: clock)
                tile(day, .systemLarge, "widget.large", locale: locale, clock: clock)
                tile(noCalendar, .systemMedium, "widget.medium.noCalendar", locale: locale, clock: clock)
                tile(noCalendar, .systemSmall, "widget.small.noCalendar", locale: locale, clock: clock)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .background(Color(white: 0.86))
    }

    /// The sizes of a large iPhone's home screen widgets.
    private func tile(_ day: WidgetDay, _ family: WidgetFamily, _ id: String, locale: Locale, clock: EventClock) -> some View {
        let size: CGSize = switch family {
        case .systemSmall: CGSize(width: 170, height: 170)
        case .systemMedium: CGSize(width: 364, height: 170)
        default: CGSize(width: 364, height: 382)
        }
        return TodayWidgetView(day: day, family: family, locale: locale, clock: clock)
            .padding(16)
            .frame(width: size.width, height: size.height)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(id)
    }
}
#endif
