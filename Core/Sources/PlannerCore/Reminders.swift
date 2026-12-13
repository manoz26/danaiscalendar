import Foundation

// MARK: - Times

/// A time of the day, without a date: 3:00, 22:30.
public struct DayTime: Codable, Sendable, Hashable, Comparable {
    /// Minutes after midnight, 0..<1440.
    public let minutes: Int

    public static let minutesPerDay = 1440

    /// Any number of minutes: 1500 is 1:00, -60 is 23:00.
    public init(minutes: Int) {
        let day = Self.minutesPerDay
        self.minutes = ((minutes % day) + day) % day
    }

    public init(_ hour: Int, _ minute: Int = 0) {
        self.init(minutes: hour * 60 + minute)
    }

    public var hour: Int { minutes / 60 }
    public var minute: Int { minutes % 60 }

    /// Minutes from noon to this time, the next day's small hours included: 23:00 is 660,
    /// 3:00 is 900. Bedtimes are compared this way: 1:00 is earlier than 3:00, later than 23:00.
    public var minutesAfterNoon: Int { DayTime(minutes: minutes - 720).minutes }

    public static func < (a: DayTime, b: DayTime) -> Bool { a.minutes < b.minutes }

    public init(from decoder: any Decoder) throws {
        self.init(minutes: try decoder.singleValueContainer().decode(Int.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(minutes)
    }
}

// MARK: - Settings

/// What the app may remind her of. All off until she turns them on.
public enum ReminderKind: String, Codable, CaseIterable, Sendable {
    case water, creatine, snack, sleep
}

/// The reminders of one device (they are not synced: the iPad and the iPhone would both
/// ring for the same glass of water).
public struct ReminderSettings: Codable, Sendable, Equatable {
    public var on: Set<ReminderKind>

    /// Water: from, until (after midnight is fine) and every how many minutes.
    public var waterFrom: DayTime
    public var waterUntil: DayTime
    public var waterEvery: Int

    public var creatineAt: DayTime

    /// Snack: how many minutes before the training, and the words that tell a training from
    /// the other events, as typed ("kick boxing, gym"). `nil`: the app's own words.
    public var snackBefore: Int
    public var snackWords: String?

    /// Sleep: when she goes to bed now, when she would like to, and the first evening.
    public var sleepNow: DayTime
    public var sleepGoal: DayTime
    public var sleepStart: PlannerDate?

    private enum CodingKeys: String, CodingKey {
        case on, waterFrom, waterUntil, waterEvery, creatineAt, snackBefore, snackWords, sleepNow, sleepGoal, sleepStart
    }

    public static let waterIntervals = [60, 90, 120, 180]
    public static let snackLeads = [30, 60, 90, 120]

    public init(
        on: Set<ReminderKind> = [], waterFrom: DayTime = DayTime(11), waterUntil: DayTime = DayTime(23), waterEvery: Int = 120,
        creatineAt: DayTime = DayTime(14), snackBefore: Int = 60, snackWords: String? = nil,
        sleepNow: DayTime = DayTime(3), sleepGoal: DayTime = DayTime(1), sleepStart: PlannerDate? = nil
    ) {
        self.on = on
        self.waterFrom = waterFrom
        self.waterUntil = waterUntil
        self.waterEvery = max(30, waterEvery)
        self.creatineAt = creatineAt
        self.snackBefore = max(0, snackBefore)
        self.snackWords = snackWords
        self.sleepNow = sleepNow
        self.sleepGoal = sleepGoal
        self.sleepStart = sleepStart
    }

    /// Anything missing or unreadable (e.g. from a newer app) is the default.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let usual = ReminderSettings()
        func read<Value: Decodable>(_ key: CodingKeys, _ fallback: Value) -> Value {
            (try? values.decodeIfPresent(Value.self, forKey: key)) ?? fallback
        }
        let names = read(.on, [String]())
        self.init(
            on: Set(names.compactMap(ReminderKind.init(rawValue:))),
            waterFrom: read(.waterFrom, usual.waterFrom), waterUntil: read(.waterUntil, usual.waterUntil),
            waterEvery: read(.waterEvery, usual.waterEvery), creatineAt: read(.creatineAt, usual.creatineAt),
            snackBefore: read(.snackBefore, usual.snackBefore),
            snackWords: try? values.decodeIfPresent(String.self, forKey: .snackWords),
            sleepNow: read(.sleepNow, usual.sleepNow), sleepGoal: read(.sleepGoal, usual.sleepGoal),
            sleepStart: try? values.decodeIfPresent(PlannerDate.self, forKey: .sleepStart)
        )
    }

    /// The times of the water reminders, in the order of her day: 11:00, 13:00, …, 23:00.
    public var waterTimes: [DayTime] {
        let start = waterFrom.minutes
        let end = waterUntil.minutes < start ? waterUntil.minutes + DayTime.minutesPerDay : waterUntil.minutes
        return stride(from: start, through: end, by: waterEvery).map(DayTime.init(minutes:))
    }

    public var sleep: SleepPlan {
        SleepPlan(now: sleepNow, goal: sleepGoal)
    }
}

// MARK: - Sleep

/// Going to bed a little earlier: 15 minutes every three evenings, until the goal.
public struct SleepPlan: Sendable, Equatable {
    public static let step = 15
    public static let eveningsPerStep = 3

    public let now: DayTime
    public let goal: DayTime

    public init(now: DayTime, goal: DayTime) {
        self.now = now
        self.goal = goal
    }

    /// The bedtime of an evening, counted from 0. A goal later than now is simply the goal.
    public func bedtime(evening: Int) -> DayTime {
        let from = now.minutesAfterNoon, to = goal.minutesAfterNoon
        guard from > to else { return goal }
        let earlier = Self.step * (max(0, evening) / Self.eveningsPerStep)
        return DayTime(minutes: max(to, from - earlier) + 720)
    }

    /// The first evening at the goal (0: at once).
    public var eveningsToGoal: Int {
        let distance = now.minutesAfterNoon - goal.minutesAfterNoon
        guard distance > 0 else { return 0 }
        return (distance + Self.step - 1) / Self.step * Self.eveningsPerStep
    }

    /// The evening a moment belongs to: until noon it is still the evening before.
    public static func evening(of date: Date, calendar: Calendar) -> PlannerDate {
        let day = PlannerDate(date: date, calendar: calendar)
        return calendar.component(.hour, from: date) < 12 ? day.adding(days: -1) : day
    }

    /// The evening whose bedtime comes next ("tonight"): at 2 in the morning still the one
    /// before, if its 3:00 has not passed. `start` is the evening the plan counts from.
    public func nextEvening(after date: Date, start: PlannerDate?, calendar: Calendar) -> PlannerDate {
        let evening = Self.evening(of: date, calendar: calendar)
        let bedtime = self.bedtime(evening: start.map { evening.daysSince1970 - $0.daysSince1970 } ?? 0)
        let clock = calendar.dateComponents([.hour, .minute], from: date)
        let now = (PlannerDate(date: date, calendar: calendar), DayTime(clock.hour ?? 0, clock.minute ?? 0))
        return (Self.day(of: bedtime, evening: evening), bedtime) > now ? evening : evening.adding(days: 1)
    }

    /// The day on which an evening's bedtime falls: 23:30 the same day, 1:00 the next one.
    public static func day(of bedtime: DayTime, evening: PlannerDate) -> PlannerDate {
        bedtime.hour < 12 ? evening.adding(days: 1) : evening
    }
}

// MARK: - Training

/// Finds the trainings among the events of the Apple Calendar, by the words in their titles.
public enum TrainingWords {
    /// "kick boxing, Γυμναστήριο" → its words, ready to compare.
    public static func split(_ text: String) -> [String] {
        text.split { ",;\n".contains($0) }.map { plain(String($0)) }.filter { $0.count >= 2 }
    }

    /// Any of the words is somewhere in the title. Capitals, accents, spaces and dashes don't
    /// matter: "Kick-Boxing", "KICKBOXING" and "kick boxing" are the same.
    public static func matches(_ title: String, words: [String]) -> Bool {
        let title = plain(title)
        return words.contains { title.contains($0) }
    }

    /// The trainings among some events, the first one first. A whole day (a camp, a trip) is none.
    public static func trainings(in events: [CalendarEvent], words: [String]) -> [CalendarEvent] {
        events
            .filter { !$0.isLong && matches($0.title, words: words) }
            .sorted { $0.start != $1.start ? $0.start < $1.start : $0.id < $1.id }
    }

    static func plain(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        return String(folded.lowercased().filter { $0.isLetter || $0.isNumber }.map { $0 == "ς" ? "σ" : $0 })
    }
}

// MARK: - The plan

/// A reminder to hand over to the system.
public struct PlannedReminder: Sendable, Equatable, Identifiable {
    public enum When: Sendable, Equatable {
        /// Every day, also when the app is not opened for weeks.
        case daily(DayTime)
        case once(PlannerDate, DayTime)
    }

    public var id: String
    public var kind: ReminderKind
    public var when: When
    /// The training (snack only).
    public var event: CalendarEvent?

    public init(id: String, kind: ReminderKind, when: When, event: CalendarEvent? = nil) {
        self.id = id
        self.kind = kind
        self.when = when
        self.event = event
    }
}

public enum ReminderPlan {
    /// iOS keeps 64 waiting notifications per app and silently drops the rest.
    public static let maxCount = 60
    /// How far ahead trainings are looked up.
    public static let daysAhead = 14
    static let maxSnacks = 12
    static let maxEvenings = 30

    /// Everything to hand over to the system at `now`, the most important first.
    ///
    /// Water and creatine repeat every day on their own. Bedtimes move, so each evening is
    /// its own reminder; once at the goal they repeat too. `events` are those of the next
    /// `daysAhead` days. Made again whenever the app opens or the calendar changes.
    public static func make(
        _ settings: ReminderSettings, trainingWords: [String], events: [CalendarEvent], now: Date, calendar: Calendar
    ) -> [PlannedReminder] {
        var plan: [PlannedReminder] = []
        if settings.on.contains(.creatine) {
            plan.append(PlannedReminder(id: "creatine", kind: .creatine, when: .daily(settings.creatineAt)))
        }
        if settings.on.contains(.water) {
            plan += settings.waterTimes.map { time in
                PlannedReminder(id: "water-\(time.minutes)", kind: .water, when: .daily(time))
            }
        }
        if settings.on.contains(.snack) {
            plan += snacks(settings, words: trainingWords, events: events, now: now, calendar: calendar)
        }
        if settings.on.contains(.sleep) {
            plan += evenings(settings, now: now, calendar: calendar)
        }
        return Array(plan.prefix(maxCount))
    }

    static func snacks(
        _ settings: ReminderSettings, words: [String], events: [CalendarEvent], now: Date, calendar: Calendar
    ) -> [PlannedReminder] {
        var seen: Set<Date> = []
        return TrainingWords.trainings(in: events, words: words)
            .compactMap { event -> PlannedReminder? in
                let moment = event.start.addingTimeInterval(-TimeInterval(settings.snackBefore * 60))
                // Two trainings at the same time (two calendars): one reminder.
                guard moment > now, seen.insert(event.start).inserted else { return nil }
                let parts = calendar.dateComponents([.hour, .minute], from: moment)
                let day = PlannerDate(date: moment, calendar: calendar)
                let time = DayTime(parts.hour ?? 0, parts.minute ?? 0)
                return PlannedReminder(id: "snack-\(day)-\(time.minutes)", kind: .snack, when: .once(day, time), event: event)
            }
            .prefix(maxSnacks).map { $0 }
    }

    static func evenings(_ settings: ReminderSettings, now: Date, calendar: Calendar) -> [PlannedReminder] {
        let sleep = settings.sleep
        let tonight = sleep.nextEvening(after: now, start: settings.sleepStart, calendar: calendar)
        let first = settings.sleepStart ?? tonight
        let done = tonight.daysSince1970 - first.daysSince1970
        guard done < sleep.eveningsToGoal else {
            return [PlannedReminder(id: "sleep", kind: .sleep, when: .daily(sleep.goal))]
        }
        return (0..<maxEvenings).map { offset in
            let evening = tonight.adding(days: offset)
            let bedtime = sleep.bedtime(evening: done + offset)
            return PlannedReminder(
                id: "sleep-\(evening)", kind: .sleep, when: .once(SleepPlan.day(of: bedtime, evening: evening), bedtime)
            )
        }
    }
}

// MARK: - Glasses of water

/// How many times she said "I drank" today. Her day ends at 5 in the morning, not at midnight.
public struct WaterLog: Codable, Sendable, Equatable {
    public var day: PlannerDate?
    public var count: Int

    public init(day: PlannerDate? = nil, count: Int = 0) {
        self.day = day
        self.count = count
    }

    static func day(of date: Date, calendar: Calendar) -> PlannerDate {
        let day = PlannerDate(date: date, calendar: calendar)
        return calendar.component(.hour, from: date) < 5 ? day.adding(days: -1) : day
    }

    public func count(at date: Date, calendar: Calendar) -> Int {
        day == Self.day(of: date, calendar: calendar) ? count : 0
    }

    public func adding(at date: Date, calendar: Calendar) -> WaterLog {
        with(count(at: date, calendar: calendar) + 1, at: date, calendar: calendar)
    }

    /// Today's glasses, corrected by hand.
    public func with(_ count: Int, at date: Date, calendar: Calendar) -> WaterLog {
        WaterLog(day: Self.day(of: date, calendar: calendar), count: max(0, count))
    }
}
