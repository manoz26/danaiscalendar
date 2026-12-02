import PlannerCore
import SwiftUI
import WidgetKit

// Shared by the widget and the app (project.yml): the app draws it in a debug screen for
// the CI screenshots, since the UI tests cannot put a widget on the home screen.

/// The home screen widget: today in big type like the planner's pages, the events still to
/// come, and the open typed things to buy. Black and white, Inter, nothing else.
struct TodayWidgetView: View {
    let day: WidgetDay
    let family: WidgetFamily
    let locale: Locale
    let clock: EventClock

    static let ink = Color.black
    static let secondary = Color(white: 0.45)
    static let faint = Color(white: 0.62)

    var body: some View {
        switch family {
        case .systemSmall:
            small
        case .systemMedium:
            medium
        default:
            large
        }
    }

    // MARK: Sizes

    /// The day, and its events (or the things to buy, without the calendar).
    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            caps(weekday)
            Text(verbatim: String(day.day.day))
                .font(.inter(.bold, size: 40))
                .foregroundStyle(Self.ink)
                .padding(.top, -2)
            Spacer(minLength: 6)
            if showsEvents {
                eventLines(limit: 3, size: 12)
            } else {
                toBuyLines(limit: 3, size: 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The day on the left; its events, and under them the things to buy, on the right.
    private var medium: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                caps(weekday)
                Text(verbatim: String(day.day.day))
                    .font(.inter(.bold, size: 48))
                    .foregroundStyle(Self.ink)
                    .padding(.top, -3)
                caps(monthName, color: Self.secondary)
                Spacer(minLength: 0)
            }
            .frame(width: 96, alignment: .leading)

            VStack(alignment: .leading, spacing: 0) {
                if showsEvents {
                    eventLines(limit: day.toBuy.isEmpty ? 6 : 4, size: 13)
                    Spacer(minLength: 8)
                    if !day.toBuy.isEmpty {
                        toBuySummary(lines: 1)
                    }
                } else {
                    // Without the calendar: the things to buy, from the top.
                    if !day.toBuy.isEmpty {
                        caps("\(toBuyTitle) · \(day.toBuy.count)")
                            .padding(.bottom, 5)
                    }
                    toBuyLines(limit: 5, size: 13)
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The whole date on top, the events, and the things to buy at the bottom.
    private var large: some View {
        VStack(alignment: .leading, spacing: 0) {
            caps(weekday)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(verbatim: String(day.day.day))
                    .font(.inter(.bold, size: 52))
                    .foregroundStyle(Self.ink)
                caps(monthName, color: Self.secondary)
            }
            .padding(.top, -4)
            Spacer(minLength: 10)
                .frame(maxHeight: 16)
            if showsEvents {
                eventLines(limit: day.toBuy.isEmpty ? 10 : 6, size: 14, spacing: 7)
                Spacer(minLength: 12)
                if !day.toBuy.isEmpty {
                    caps(toBuyTitle)
                        .padding(.bottom, 6)
                    toBuyLines(limit: 4, size: 14, spacing: 6, withBoxes: true)
                }
            } else {
                // Without the calendar: the things to buy (or nothing planned) under the date.
                if !day.toBuy.isEmpty {
                    caps(toBuyTitle)
                        .padding(.bottom, 6)
                }
                toBuyLines(limit: 9, size: 14, spacing: 6, withBoxes: true)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Parts

    /// Events are shown once the app may read the calendar.
    private var showsEvents: Bool {
        day.calendarAllowed
    }

    private func caps(_ text: String, color: Color = TodayWidgetView.secondary) -> some View {
        Text(verbatim: PlannerText.uppercased(text, locale: locale))
            .font(.inter(.semibold, size: 10))
            .tracking(1.6)
            .foregroundStyle(color)
            .lineLimit(1)
    }

    /// The day's events: the time (a little fainter) and the title, one line each; the rest
    /// as "+N". Nothing planned: one quiet line.
    @ViewBuilder
    private func eventLines(limit: Int, size: CGFloat, spacing: CGFloat = 4) -> some View {
        if day.events.isEmpty {
            empty(size: size)
        } else {
            let fits = day.events.count > limit ? limit - 1 : limit
            VStack(alignment: .leading, spacing: spacing) {
                ForEach(Array(day.events.prefix(fits).enumerated()), id: \.offset) { _, event in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if !event.isLong {
                            Text(verbatim: clock.time(event.start))
                                .font(.inter(.medium, size: size - 1))
                                .foregroundStyle(Self.secondary)
                                .monospacedDigit()
                        }
                        Text(verbatim: event.trimmedTitle)
                            .font(.inter(.regular, size: size))
                            .foregroundStyle(Self.ink)
                    }
                    .lineLimit(1)
                }
                if day.events.count > fits {
                    more(day.events.count - fits, size: size)
                }
            }
        }
    }

    /// The open things to buy, one per line; with `withBoxes`, after a small printed box like
    /// the To Buy page's.
    @ViewBuilder
    private func toBuyLines(limit: Int, size: CGFloat, spacing: CGFloat = 4, withBoxes: Bool = false) -> some View {
        if day.toBuy.isEmpty {
            empty(size: size)
        } else {
            let fits = day.toBuy.count > limit ? limit - 1 : limit
            VStack(alignment: .leading, spacing: spacing) {
                ForEach(Array(day.toBuy.prefix(fits).enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .center, spacing: 8) {
                        if withBoxes {
                            Rectangle()
                                .strokeBorder(Self.faint, lineWidth: 1)
                                .frame(width: size * 0.62, height: size * 0.62)
                        }
                        Text(verbatim: item)
                            .font(.inter(.regular, size: size))
                            .foregroundStyle(Self.ink)
                            .lineLimit(1)
                    }
                }
                if day.toBuy.count > fits {
                    more(day.toBuy.count - fits, size: size)
                }
            }
        }
    }

    /// "TO BUY · 4" and the things on one or more lines, separated by dots.
    private func toBuySummary(lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            caps("\(toBuyTitle) · \(day.toBuy.count)")
            Text(verbatim: day.toBuy.joined(separator: " · "))
                .font(.inter(.regular, size: 13))
                .foregroundStyle(Self.ink)
                .lineLimit(lines)
        }
    }

    private func more(_ count: Int, size: CGFloat) -> some View {
        Text(verbatim: "+\(count)")
            .font(.inter(.medium, size: size - 1))
            .foregroundStyle(Self.secondary)
    }

    private func empty(size: CGFloat) -> some View {
        Text("Nothing planned for today.")
            .font(.inter(.regular, size: size))
            .foregroundStyle(Self.secondary)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Texts

    /// "Wednesday" / "Τετάρτη".
    private var weekday: String {
        let formatter = DateFormatter()
        formatter.locale = locale
        return formatter.standaloneWeekdaySymbols[day.day.weekday.rawValue - 1]
    }

    /// "March" / "Μάρτιος".
    private var monthName: String {
        CalendarNames.monthName(day.day.month, locale: locale)
    }

    private var toBuyTitle: String {
        String(localized: "To buy", comment: "Title of the shopping list page (printed in capitals) and VoiceOver label of the bag button in the top bar.")
    }
}
