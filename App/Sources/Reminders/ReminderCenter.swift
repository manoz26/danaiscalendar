import Foundation
import PlannerCore
import UserNotifications

/// May the app show notifications?
enum ReminderAccess: String, Sendable {
    case notAsked, allowed, denied
}

/// A reminder with its texts, ready for the system.
struct ReminderMessage: Sendable, Equatable {
    var id: String
    var kind: ReminderKind
    var when: PlannedReminder.When
    var title: String
    var body: String
}

/// Where the reminders go: the system's notifications, or a list in memory (UI tests).
protocol ReminderCenter: Sendable {
    func access() async -> ReminderAccess
    /// The system's question, the first time.
    func requestAccess() async -> ReminderAccess
    /// The waiting reminders become exactly these. Returns how many could not be added.
    func apply(_ messages: [ReminderMessage]) async -> Int
    /// Takes away shown reminders that are no use any more: those of `kind` (`nil`: of any)
    /// that were shown before `date`.
    func clearShown(_ kind: ReminderKind?, before date: Date) async
}

/// The system's notifications. Local ones only: nothing is sent to or by a server.
///
/// Everything here runs off the main thread, and the system answers on its own queues: the
/// closures must not belong to the main actor.
struct SystemReminderCenter: ReminderCenter {
    func access() async -> ReminderAccess {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                let access: ReminderAccess = switch settings.authorizationStatus {
                case .notDetermined: .notAsked
                case .denied: .denied
                default: .allowed
                }
                continuation.resume(returning: access)
            }
        }
    }

    func requestAccess() async -> ReminderAccess {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, error in
                if let error {
                    AppLog.error("Could not ask for notifications", error)
                }
                continuation.resume()
            }
        }
        return await access()
    }

    func apply(_ messages: [ReminderMessage]) async -> Int {
        let planned = Set(messages.map(\.id))
        let stale = await waiting().filter { !planned.contains($0) }
        if !stale.isEmpty {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: stale)
        }
        var failed = 0
        for message in messages {
            // One with the same id is replaced.
            let added = await add(message)
            if !added {
                failed += 1
            }
        }
        return failed
    }

    func clearShown(_ kind: ReminderKind?, before date: Date) async {
        let shown: [String] = await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getDeliveredNotifications { notifications in
                let old = notifications.filter { notification in
                    notification.date < date && (kind == nil || notification.request.content.threadIdentifier == kind?.rawValue)
                }
                continuation.resume(returning: old.map(\.request.identifier))
            }
        }
        if !shown.isEmpty {
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: shown)
        }
    }

    #if DEBUG
    /// For the UI tests: "waiting 1, next 22:58, shown 0".
    func debugState() async -> String {
        let (count, next): (Int, Date?) = await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
                let dates = requests.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }
                continuation.resume(returning: (requests.count, dates.min()))
            }
        }
        let shown: Int = await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getDeliveredNotifications { continuation.resume(returning: $0.count) }
        }
        let time = next.map { $0.formatted(.iso8601) } ?? "none"
        return "waiting \(count), next \(time), shown \(shown)"
    }
    #endif

    private func waiting() async -> [String] {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
                continuation.resume(returning: requests.map(\.identifier))
            }
        }
    }

    private func add(_ message: ReminderMessage) async -> Bool {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().add(Self.request(for: message)) { error in
                if let error {
                    AppLog.error("Could not set a reminder", error)
                }
                continuation.resume(returning: error == nil)
            }
        }
    }

    /// The notification of a reminder. Water has the button "I drank"; bedtime makes no sound.
    static func request(for message: ReminderMessage) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        content.sound = message.kind == .sleep ? nil : .default
        // Those of one kind are stacked together.
        content.threadIdentifier = message.kind.rawValue
        content.categoryIdentifier = message.kind.rawValue
        let trigger: UNCalendarNotificationTrigger
        switch message.when {
        case .daily(let time):
            trigger = UNCalendarNotificationTrigger(
                dateMatching: DateComponents(hour: time.hour, minute: time.minute), repeats: true
            )
        case .once(let day, let time):
            trigger = UNCalendarNotificationTrigger(
                dateMatching: DateComponents(
                    calendar: Calendar(identifier: .gregorian),
                    year: day.year, month: day.month, day: day.day, hour: time.hour, minute: time.minute
                ),
                repeats: false
            )
        }
        return UNNotificationRequest(identifier: message.id, content: content, trigger: trigger)
    }
}

/// What the app does when a reminder is shown while it is open, or answered.
final class ReminderResponder: NSObject, UNUserNotificationCenterDelegate {
    nonisolated static let drank = "drank"

    nonisolated private let onDrank: @MainActor @Sendable () -> Void

    init(onDrank: @escaping @MainActor @Sendable () -> Void) {
        self.onDrank = onDrank
    }

    /// The button "I drank" under the water reminder; it does not open the app.
    static var waterCategory: UNNotificationCategory {
        UNNotificationCategory(
            identifier: ReminderKind.water.rawValue,
            actions: [UNNotificationAction(
                identifier: drank,
                title: String(localized: "I drank", comment: "Button under the water reminder (a notification): she drank a glass.")
            )],
            intentIdentifiers: []
        )
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let drank = response.actionIdentifier == Self.drank
        let onDrank = onDrank
        // The system waits for the answer before it puts the app to sleep again.
        nonisolated(unsafe) let done = completionHandler
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if drank {
                    onDrank()
                }
                done()
            }
        }
    }
}

#if DEBUG
/// `-DCFakeNotifications ask|yes|no`: the reminders of the UI tests, in memory only.
actor FakeReminderCenter: ReminderCenter {
    private var state: ReminderAccess
    private var waiting: [ReminderMessage] = []

    init(_ answer: String) {
        state = switch answer {
        case "no": .denied
        case "ask": .notAsked
        default: .allowed
        }
    }

    func access() async -> ReminderAccess { state }

    func requestAccess() async -> ReminderAccess {
        if state == .notAsked {
            state = .allowed
        }
        return state
    }

    func apply(_ messages: [ReminderMessage]) async -> Int {
        waiting = messages
        return 0
    }

    func clearShown(_ kind: ReminderKind?, before date: Date) async {}
}
#endif
