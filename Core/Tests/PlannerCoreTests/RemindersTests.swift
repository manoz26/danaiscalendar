import Foundation
import Testing
@testable import PlannerCore

private let athens: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Athens")!
    return calendar
}()

private func day(_ year: Int, _ month: Int, _ day: Int) -> PlannerDate {
    PlannerDate(year: year, month: month, day: day)
}

/// A moment in Athens.
private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    athens.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private func event(_ title: String, _ start: Date, allDay: Bool = false, id: String? = nil) -> CalendarEvent {
    CalendarEvent(
        eventID: id ?? title, title: title, start: start, end: start.addingTimeInterval(allDay ? 86_400 : 3600),
        isAllDay: allDay, calendarID: "c"
    )
}

@Suite("Reminders")
struct RemindersTests {
    private let words = TrainingWords.split("kick boxing, κικ μποξ, προπόνηση")

    private func plan(_ settings: ReminderSettings, events: [CalendarEvent] = [], now: Date) -> [PlannedReminder] {
        ReminderPlan.make(settings, trainingWords: words, events: events, now: now, calendar: athens)
    }

    @Test func everythingIsOffAtFirst() {
        let settings = ReminderSettings()
        #expect(settings.on.isEmpty)
        #expect(plan(settings, events: [event("Kick boxing", at(2026, 12, 15, 19))], now: at(2026, 12, 14, 12)).isEmpty)
    }

    @Test func waterEveryTwoHoursWhileSheIsAwake() {
        var settings = ReminderSettings()
        #expect(settings.waterTimes == [11, 13, 15, 17, 19, 21, 23].map { DayTime($0) })
        settings.waterEvery = 180
        #expect(settings.waterTimes == [11, 14, 17, 20, 23].map { DayTime($0) })
        // Up until after midnight.
        settings.waterFrom = DayTime(12, 30)
        settings.waterUntil = DayTime(1)
        settings.waterEvery = 120
        #expect(settings.waterTimes == [DayTime(12, 30), DayTime(14, 30), DayTime(16, 30), DayTime(18, 30), DayTime(20, 30), DayTime(22, 30), DayTime(0, 30)])

        settings.on = [.water]
        let reminders = plan(settings, now: at(2026, 12, 14, 12))
        #expect(reminders.map(\.when) == settings.waterTimes.map(PlannedReminder.When.daily))
        #expect(Set(reminders.map(\.id)).count == reminders.count)
    }

    @Test func creatineOnceADay() {
        let settings = ReminderSettings(on: [.creatine], creatineAt: DayTime(13, 45))
        #expect(plan(settings, now: at(2026, 12, 14, 12)) == [
            PlannedReminder(id: "creatine", kind: .creatine, when: .daily(DayTime(13, 45))),
        ])
    }

    @Test func trainingIsFoundByItsWords() {
        #expect(words == ["kickboxing", "κικμποξ", "προπονηση"])
        for title in ["Kick boxing", "KICKBOXING με Γιώργο", "kick-boxing 7μμ", "Κικ μποξ", "ΠΡΟΠΟΝΗΣΗ", "Προπόνηση ποδιών"] {
            #expect(TrainingWords.matches(title, words: words), "\(title)")
        }
        for title in ["Boxing day sales", "Οδοντίατρος", "", "Kick-off meeting"] {
            #expect(!TrainingWords.matches(title, words: words), "\(title)")
        }
        // A final ς in the word or in the title.
        #expect(TrainingWords.matches("ΑΓΩΝΑΣ", words: TrainingWords.split("αγώνας")))
        // Nothing typed: no event is a training.
        #expect(!TrainingWords.matches("Kick boxing", words: TrainingWords.split(" , ")))
    }

    @Test func snackAnHourBeforeEachTraining() {
        let settings = ReminderSettings(on: [.snack])
        let now = at(2026, 12, 14, 12)
        let tonight = event("Kick boxing", at(2026, 12, 14, 19))
        let reminders = plan(settings, events: [
            event("Kick boxing", at(2026, 12, 16, 19, 30), id: "later"),
            tonight,
            // The same training in a second calendar.
            event("Προπόνηση", at(2026, 12, 14, 19), id: "copy"),
            event("Οδοντίατρος", at(2026, 12, 15, 10)),
            event("Kick boxing camp", at(2026, 12, 19, 0), allDay: true),
            // Its time has passed: 12:30 - 60 minutes.
            event("Kick boxing", at(2026, 12, 14, 12, 30), id: "soon"),
        ], now: now)
        #expect(reminders.map(\.when) == [
            .once(day(2026, 12, 14), DayTime(18)), .once(day(2026, 12, 16), DayTime(18, 30)),
        ])
        #expect(reminders.first?.kind == .snack)
        #expect(reminders.first?.event?.start == tonight.start)

        // Half past midnight: the reminder is on the day before.
        let early = plan(settings, events: [event("Kick boxing", at(2026, 12, 18, 0, 30))], now: now)
        #expect(early.map(\.when) == [.once(day(2026, 12, 17), DayTime(23, 30))])
    }

    @Test func bedtimeMovesAQuarterEveryThreeEvenings() {
        let sleep = ReminderSettings().sleep
        #expect(sleep.bedtime(evening: -2) == DayTime(3))
        #expect(sleep.bedtime(evening: 0) == DayTime(3))
        #expect(sleep.bedtime(evening: 2) == DayTime(3))
        #expect(sleep.bedtime(evening: 3) == DayTime(2, 45))
        #expect(sleep.bedtime(evening: 12) == DayTime(2))
        #expect(sleep.eveningsToGoal == 24)
        #expect(sleep.bedtime(evening: 23) == DayTime(1, 15))
        #expect(sleep.bedtime(evening: 24) == DayTime(1))
        #expect(sleep.bedtime(evening: 400) == DayTime(1))
        // Across midnight.
        let early = SleepPlan(now: DayTime(0, 15), goal: DayTime(23, 10))
        #expect(early.bedtime(evening: 3) == DayTime(0))
        #expect(early.bedtime(evening: 6) == DayTime(23, 45))
        #expect(early.bedtime(evening: early.eveningsToGoal) == DayTime(23, 10))
        #expect(early.bedtime(evening: early.eveningsToGoal - 1) > DayTime(23, 10))
        // Already there, or a goal later than now.
        #expect(SleepPlan(now: DayTime(1), goal: DayTime(1)).eveningsToGoal == 0)
        #expect(SleepPlan(now: DayTime(0), goal: DayTime(1)).bedtime(evening: 0) == DayTime(1))
    }

    @Test func tonightIsTheNextBedtime() {
        let sleep = ReminderSettings().sleep
        let start = day(2026, 12, 14)
        func evening(_ date: Date) -> PlannerDate { sleep.nextEvening(after: date, start: start, calendar: athens) }
        #expect(evening(at(2026, 12, 14, 20)) == start)
        #expect(evening(at(2026, 12, 15, 2, 59)) == start)
        // Its 3:00 has come: the next one, also in the morning.
        #expect(evening(at(2026, 12, 15, 3)) == day(2026, 12, 15))
        #expect(evening(at(2026, 12, 15, 10)) == day(2026, 12, 15))
        #expect(evening(at(2026, 12, 15, 18)) == day(2026, 12, 15))
        // Turned on in the morning: from this evening on.
        #expect(sleep.nextEvening(after: at(2026, 12, 14, 9, 41), start: nil, calendar: athens) == start)
        // Before midnight.
        let early = SleepPlan(now: DayTime(23, 30), goal: DayTime(23, 30))
        #expect(early.nextEvening(after: at(2026, 12, 14, 23), start: nil, calendar: athens) == start)
        #expect(early.nextEvening(after: at(2026, 12, 14, 23, 45), start: nil, calendar: athens) == day(2026, 12, 15))
    }

    @Test func eachEveningHasItsOwnReminderUntilTheGoal() {
        let start = day(2026, 12, 14)
        let settings = ReminderSettings(on: [.sleep], sleepStart: start)
        // The first evening's 3:00 is on the 15th.
        let first = plan(settings, now: at(2026, 12, 14, 20))
        #expect(first.first?.when == .once(day(2026, 12, 15), DayTime(3)))
        #expect(first[3].when == .once(day(2026, 12, 18), DayTime(2, 45)))
        #expect(first.count == ReminderPlan.maxEvenings)
        #expect(first.last?.when == .once(day(2027, 1, 13), DayTime(1)))
        // At 2 in the morning it is still the same evening; at 4 its time has passed.
        #expect(plan(settings, now: at(2026, 12, 15, 2)).first?.when == .once(day(2026, 12, 15), DayTime(3)))
        #expect(plan(settings, now: at(2026, 12, 15, 4)).first?.when == .once(day(2026, 12, 16), DayTime(3)))
        // At the goal: every day, on its own.
        #expect(plan(settings, now: at(2027, 1, 7, 20)) == [PlannedReminder(id: "sleep", kind: .sleep, when: .daily(DayTime(1)))])
        // The evening before it is not there yet.
        #expect(plan(settings, now: at(2027, 1, 6, 20)).first?.when == .once(day(2027, 1, 7), DayTime(1, 15)))
    }

    @Test func neverMoreThanTheSystemKeeps() {
        let settings = ReminderSettings(
            on: Set(ReminderKind.allCases), waterFrom: DayTime(8), waterUntil: DayTime(7, 30), waterEvery: 60
        )
        let events = (0..<40).map { event("Kick boxing", at(2026, 12, 14, 19).addingTimeInterval(Double($0) * 7200), id: "\($0)") }
        let reminders = plan(settings, events: events, now: at(2026, 12, 14, 12))
        #expect(reminders.count == ReminderPlan.maxCount)
        #expect(Set(reminders.map(\.id)).count == reminders.count)
        #expect(reminders.filter { $0.kind == .water }.count == 24)
        #expect(reminders.filter { $0.kind == .snack }.count == ReminderPlan.maxSnacks)
        #expect(reminders.contains { $0.kind == .creatine })
        // The evenings that did not fit are the far ones.
        #expect(reminders.last?.kind == .sleep)
    }

    @Test func settingsSurviveTheFileAndOddValues() throws {
        let settings = ReminderSettings(
            on: [.water, .sleep], waterFrom: DayTime(10, 30), waterEvery: 90, snackBefore: 30, snackWords: "yoga",
            sleepStart: day(2026, 12, 14)
        )
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(ReminderSettings.self, from: data) == settings)
        let odd = Data(#"{"on":["water","dance"],"waterEvery":0,"waterFrom":"x","sleepGoal":30}"#.utf8)
        let read = try JSONDecoder().decode(ReminderSettings.self, from: odd)
        #expect(read.on == [.water])
        #expect(read.waterEvery == 30)
        #expect(read.waterFrom == DayTime(11))
        #expect(read.sleepGoal == DayTime(0, 30))
        #expect(try JSONDecoder().decode(ReminderSettings.self, from: Data("{}".utf8)) == ReminderSettings())
    }

    @Test func glassesAreCountedUntilFiveInTheMorning() {
        var log = WaterLog()
        #expect(log.count(at: at(2026, 12, 14, 11), calendar: athens) == 0)
        log = log.adding(at: at(2026, 12, 14, 11), calendar: athens)
        log = log.adding(at: at(2026, 12, 14, 23), calendar: athens)
        log = log.adding(at: at(2026, 12, 15, 1), calendar: athens)
        #expect(log.count(at: at(2026, 12, 15, 2), calendar: athens) == 3)
        #expect(log.count(at: at(2026, 12, 15, 11), calendar: athens) == 0)
        #expect(log.adding(at: at(2026, 12, 15, 11), calendar: athens).count == 1)
    }
}
