import BackgroundTasks
import Foundation
import Observation
import PlannerCore
import SwiftUI
import UIKit
import UserNotifications

/// Keys of the reminders in UserDefaults.
enum ReminderDefaults {
    static let settings = "DCReminders"
    static let water = "DCWaterLog"

    static let all = [settings, water]
}

/// The reminders (Settings → Reminders): water every two hours, creatine once a day, a
/// snack before each training of the Apple Calendar, and a bedtime that comes a little
/// earlier every three days. All off until she turns them on.
///
/// They are local notifications of this device, and their settings stay on it: synced, the
/// iPad and the iPhone would both ring. What to remind of and when is `ReminderPlan`'s;
/// here the plan is made again whenever something changes (a setting, the calendar, the
/// day) and handed over to the system, which shows the reminders with the app closed.
///
/// The titles of the trainings are the user's content: they are never written to the log.
@MainActor
@Observable
final class ReminderBook {
    /// The background refresh that looks for new trainings (repeated in project.yml).
    nonisolated static let refreshTask = "com.manoz26.danaiscalendar.reminders"

    private(set) var settings: ReminderSettings
    private(set) var access = ReminderAccess.notAsked
    private(set) var water: WaterLog
    /// What the system has now.
    private(set) var planned: [PlannedReminder] = []

    @ObservationIgnored private let calendarBook: CalendarBook
    @ObservationIgnored private let center: any ReminderCenter
    @ObservationIgnored private var responder: ReminderResponder?
    @ObservationIgnored private var handedOver: [ReminderMessage]?
    /// One change after the other.
    @ObservationIgnored private var work: Task<Void, Never>?

    init(calendar: CalendarBook) {
        calendarBook = calendar
        center = Self.makeCenter()
        let defaults = UserDefaults.standard
        settings = Self.read(ReminderSettings.self, ReminderDefaults.settings, from: defaults) ?? ReminderSettings()
        water = Self.read(WaterLog.self, ReminderDefaults.water, from: defaults) ?? WaterLog()
        #if DEBUG
        if LaunchOptions.waterSoon {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: Date())
            settings.waterFrom = DayTime(parts.hour ?? 0, (parts.minute ?? 0) + 2)
            settings.waterUntil = settings.waterFrom
        }
        #endif
        let responder = ReminderResponder { [weak self] in
            self?.drank()
        }
        self.responder = responder
        // Set before the app finishes launching: "I drank" may be what launched it.
        UNUserNotificationCenter.current().delegate = responder
        UNUserNotificationCenter.current().setNotificationCategories([ReminderResponder.waterCategory])
        AppLog.info("Reminders on: \(Self.names(settings.on))")
    }

    private static func makeCenter() -> any ReminderCenter {
        #if DEBUG
        if let answer = LaunchOptions.fakeNotifications {
            return FakeReminderCenter(answer)
        }
        #endif
        return SystemReminderCenter()
    }

    // MARK: - Settings

    func isOn(_ kind: ReminderKind) -> Bool {
        settings.on.contains(kind)
    }

    /// Turns a reminder on or off. The first one asks for the system's permission.
    func turn(_ kind: ReminderKind, on: Bool) {
        guard on != isOn(kind) else { return }
        change { settings in
            if on {
                settings.on.insert(kind)
                if kind == .sleep {
                    settings.sleepStart = firstEvening(of: settings)
                }
            } else {
                settings.on.remove(kind)
            }
        }
        AppLog.info("Reminders on: \(Self.names(settings.on))")
        guard on, access == .notAsked else { return }
        Task {
            access = await center.requestAccess()
            AppLog.info("Notifications: \(access.rawValue)")
            replan(force: true)
        }
    }

    /// Any other change. New bedtimes start counting from this evening.
    func change(_ edit: (inout ReminderSettings) -> Void) {
        var new = settings
        edit(&new)
        if new.sleepNow != settings.sleepNow || new.sleepGoal != settings.sleepGoal {
            new.sleepStart = firstEvening(of: new)
        }
        guard new != settings else { return }
        settings = new
        Self.write(new, ReminderDefaults.settings)
        replan()
    }

    /// The words that tell a training from the other events: hers, or the app's.
    static var usualWords: String {
        String(localized: "kick boxing, training, workout", comment: "Reminders → Snack: the words that tell a training from the other events of the Apple Calendar, separated by commas.")
    }

    var words: String { settings.snackWords ?? Self.usualWords }

    /// Her own words; empty (or the app's own): the app's.
    func setWords(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let usual = TrainingWords.split(clean).isEmpty || clean == Self.usualWords
        change { $0.snackWords = usual ? nil : clean }
    }

    // MARK: - Facts for the screen

    /// The next training of the calendar, if one is found.
    var nextTraining: CalendarEvent? {
        let now = AppClock.now
        return TrainingWords.trainings(in: upcomingEvents, words: TrainingWords.split(words)).first { $0.start > now }
    }

    /// Tonight's bedtime, and in how many days she gets to the goal (0: she is there).
    var bedtime: (tonight: DayTime, daysLeft: Int) {
        let sleep = settings.sleep
        let start = settings.sleepStart
        let tonight = sleep.nextEvening(after: AppClock.now, start: start, calendar: calendar)
        let evening = tonight.daysSince1970 - (start ?? tonight).daysSince1970
        return (sleep.bedtime(evening: evening), max(0, sleep.eveningsToGoal - evening))
    }

    var glassesToday: Int {
        water.count(at: AppClock.now, calendar: calendar)
    }

    func setGlasses(_ count: Int) {
        water = water.with(count, at: AppClock.now, calendar: calendar)
        Self.write(water, ReminderDefaults.water)
    }

    /// "I drank", from the notification: a glass more, and the older water reminders go.
    private func drank() {
        water = water.adding(at: AppClock.now, calendar: calendar)
        Self.write(water, ReminderDefaults.water)
        AppLog.info("Water: a glass more")
        let center = center
        Task {
            await center.clearShown(.water, before: .distantFuture)
        }
    }

    private var calendar: Calendar { PlannerLocale.calendar(locale: AppLocale.current) }

    /// The evening new bedtimes count from: tonight.
    private func firstEvening(of settings: ReminderSettings) -> PlannerDate {
        settings.sleep.nextEvening(after: AppClock.now, start: nil, calendar: calendar)
    }

    private var upcomingEvents: [CalendarEvent] {
        let today = PlannerDate(date: AppClock.now, calendar: calendar)
        return calendarBook.events(from: today, through: today.adding(days: ReminderPlan.daysAhead))
    }

    // MARK: - Handing over to the system

    /// The app opened: the permission may have changed in the Settings app, the days moved on,
    /// and reminders shown hours ago are no use any more.
    func becameActive() {
        let center = center
        Task {
            let new = await center.access()
            if new != access {
                access = new
                AppLog.info("Notifications: \(new.rawValue)")
                replan(force: true)
            } else {
                replan()
            }
            if !settings.on.isEmpty {
                await center.clearShown(nil, before: Date().addingTimeInterval(-3 * 3600))
            }
            #if DEBUG
            await readDebugSystem()
            #endif
        }
    }

    /// Makes the plan again and gives it to the system, if it is not the one it has.
    func replan(force: Bool = false) {
        let plan = ReminderPlan.make(
            settings, trainingWords: TrainingWords.split(words),
            events: isOn(.snack) ? upcomingEvents : [], now: AppClock.now, calendar: calendar
        )
        planned = plan
        // Without the permission the system shows nothing: it gets the plan once it is given.
        guard access == .allowed else {
            handedOver = nil
            return
        }
        let messages = plan.map(message)
        guard force || messages != handedOver else { return }
        handedOver = messages
        let center = center
        let before = work
        work = Task {
            await before?.value
            let failed = await center.apply(messages)
            let counts = ReminderKind.allCases.map { kind in "\(kind.rawValue) \(plan.filter { $0.kind == kind }.count)" }
            AppLog.info("Reminders set: \(counts.joined(separator: ", "))\(failed == 0 ? "" : ", failed \(failed)")")
            #if DEBUG
            await readDebugSystem()
            #endif
        }
    }

    /// The app goes to the background: ask the system to wake it up later, to see new
    /// trainings even if she does not open it. Only useful for the snack.
    func scheduleRefresh() {
        guard isOn(.snack), calendarBook.isAllowed else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTask)
        request.earliestBeginDate = Date().addingTimeInterval(6 * 3600)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Not in the simulator, or with Background App Refresh off: the plan is made when the app opens.
            AppLog.info("No background refresh for the reminders: \(String(reflecting: error))")
        }
    }

    /// The system woke the app up in the background.
    func refreshInBackground() async {
        AppLog.info("Background refresh of the reminders")
        scheduleRefresh()
        access = await center.access()
        calendarBook.reload()
        replan()
        await work?.value
    }

    // MARK: - Texts

    private func message(for reminder: PlannedReminder) -> ReminderMessage {
        let title: String
        let body: String
        switch reminder.kind {
        case .water:
            title = String(localized: "Time for water", comment: "Title of the water reminder (a notification).")
            body = String(localized: "One glass, and on you go.", comment: "Text of the water reminder (a notification).")
        case .creatine:
            title = String(localized: "Creatine", comment: "The creatine reminder: section in Settings → Reminders and title of the notification.")
            body = String(localized: "Today's creatine, with a glass of water.", comment: "Text of the creatine reminder (a notification).")
        case .snack:
            title = String(localized: "Eat something small", comment: "Title of the reminder before a training (a notification).")
            let name = reminder.event?.trimmedTitle ?? ""
            let time = reminder.event.map { EventClock.current.time($0.start) } ?? ""
            body = String(localized: "\(name), \(time). A banana or a yoghurt is enough.", comment: "Text of the reminder before a training (a notification), e.g. 'Kick boxing, 19:30. A banana or a yoghurt is enough.'")
        case .sleep:
            title = String(localized: "Time for bed", comment: "Title of the bedtime reminder (a notification).")
            body = String(localized: "Put the screen away and rest. Good night.", comment: "Text of the bedtime reminder (a notification).")
        }
        return ReminderMessage(id: reminder.id, kind: reminder.kind, when: reminder.when, title: title, body: body)
    }

    // MARK: - Keeping

    private static func names(_ kinds: Set<ReminderKind>) -> String {
        kinds.isEmpty ? "none" : kinds.map(\.rawValue).sorted().joined(separator: ", ")
    }

    private static func read<Value: Decodable>(_ type: Value.Type, _ key: String, from defaults: UserDefaults) -> Value? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            AppLog.error("Could not read \(key)", error)
            return nil
        }
    }

    private static func write<Value: Encodable>(_ value: Value, _ key: String) {
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(value), forKey: key)
        } catch {
            AppLog.error("Could not save \(key)", error)
        }
    }

    #if DEBUG
    /// For the UI tests: the permission and how many reminders of each kind are set.
    var debugSummary: String {
        let counts = ReminderKind.allCases.map { kind in "\(kind.rawValue) \(planned.filter { $0.kind == kind }.count)" }
        return "\(access.rawValue): \(counts.joined(separator: ", "))"
    }

    /// For the UI tests: what the system itself has, waiting and shown.
    private(set) var debugSystem = ""

    private func readDebugSystem() async {
        guard let center = center as? SystemReminderCenter else { return }
        debugSystem = await center.debugState()
    }
    #endif
}

/// Keeps the reminders up to date while the app runs: the calendar changed, the app opened
/// or went to the background, the clock or the time zone changed.
struct ReminderUpdates: ViewModifier {
    let book: ReminderBook
    let calendar: CalendarBook

    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onChange(of: calendar.revision) { book.replan() }
            .onChange(of: calendar.access) { book.replan() }
            .onChange(of: scenePhase, initial: true) { _, phase in
                switch phase {
                case .active: book.becameActive()
                case .background: book.scheduleRefresh()
                default: break
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                book.replan(force: true)
            }
            #if DEBUG
            .overlay(alignment: .bottomTrailing) {
                Text(verbatim: book.debugSummary)
                    .font(.system(size: 2))
                    .foregroundStyle(.clear)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("debug.reminders")
            }
            #endif
    }
}
