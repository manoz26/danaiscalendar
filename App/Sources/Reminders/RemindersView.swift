import PlannerCore
import SwiftUI
import UIKit

/// Settings → Reminders: water, creatine, the snack before a training and the bedtime, each
/// with its switch and, when it is on, its times. They are notifications of this device.
struct RemindersView: View {
    let book: ReminderBook
    let calendar: CalendarBook

    @State private var words = ""
    @FocusState private var typingWords: Bool

    var body: some View {
        List {
            if book.access == .denied {
                deniedSection
            }
            waterSection
            creatineSection
            snackSection
            sleepSection
            Section {
            } footer: {
                footnote(Text("The reminders come only on the device you turn them on. Best on the one you always have with you."))
            }
        }
        .listStyle(.insetGrouped)
        .textCase(nil)
        .scrollContentBackground(.hidden)
        .background(Paper.fill)
        .navigationTitle(Text("Reminders"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .onAppear { words = book.words }
        .onDisappear(perform: saveWords)
        .onChange(of: typingWords) { _, typing in
            if !typing { saveWords() }
        }
        .animation(.default, value: book.settings.on)
    }

    // MARK: - Sections

    /// Notifications were refused: only the Settings app can allow them.
    private var deniedSection: some View {
        Section {
            Button {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                label(Text("Open Settings"))
            }
            .accessibilityIdentifier("reminders.openSettings")
            .listRowBackground(Paper.background)
        } footer: {
            footnote(Text("Notifications are off for Danai's Calendar. Allow them in the Settings app, so that the reminders can appear."))
        }
    }

    private var waterSection: some View {
        Section {
            toggle(.water, Text("Remind me"))
            if book.isOn(.water) {
                time(Text("From", comment: "Reminders → Water: the first reminder of the day."), \.waterFrom, "reminders.water.from")
                time(Text("Until", comment: "Reminders → Water: the last reminder of the day."), \.waterUntil, "reminders.water.until")
                picker(Text("Every", comment: "Reminders → Water: every how long, e.g. 'Every 2 hours'."), \.waterEvery, ReminderSettings.waterIntervals, "reminders.water.every")
                Stepper(value: Binding(get: { book.glassesToday }, set: { book.setGlasses($0) }), in: 0...40) {
                    label(Text("Glasses today: \(book.glassesToday)", comment: "Reminders → Water: how many times she tapped 'I drank' today."))
                }
                .accessibilityIdentifier("reminders.water.glasses")
                .listRowBackground(Paper.background)
            }
        } header: {
            CapsLabel("Water")
        } footer: {
            if book.isOn(.water) {
                footnote(Text("Reminders a day: \(book.settings.waterTimes.count). Hold one down and tap “I drank” to count a glass.", comment: "Reminders → Water: how many reminders a day."))
            } else {
                footnote(Text("A reminder every 2 hours while you are awake, with a button “I drank”."))
            }
        }
    }

    private var creatineSection: some View {
        Section {
            toggle(.creatine, Text("Remind me"))
            if book.isOn(.creatine) {
                time(Text("Every day at", comment: "Reminders → Creatine: the time of the reminder."), \.creatineAt, "reminders.creatine.at")
            }
        } header: {
            CapsLabel("Creatine")
        } footer: {
            footnote(Text("One reminder a day, always at the same time."))
        }
    }

    private var snackSection: some View {
        Section {
            toggle(.snack, Text("Remind me"))
            if book.isOn(.snack) {
                picker(Text("How long before", comment: "Reminders → Snack: how long before the training."), \.snackBefore, ReminderSettings.snackLeads, "reminders.snack.before")
                if calendar.access == .allowed {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Words in the training's title")
                            .font(.inter(.regular, size: 13, relativeTo: .footnote))
                            .foregroundStyle(Paper.secondary)
                        TextField(text: $words, prompt: Text(verbatim: ReminderBook.usualWords)) {
                            Text("Words in the training's title")
                        }
                        .font(.inter(.regular, size: 17, relativeTo: .body))
                        .foregroundStyle(Paper.ink)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.done)
                        .focused($typingWords)
                        .onSubmit(saveWords)
                        .accessibilityIdentifier("reminders.snack.words")
                    }
                    .listRowBackground(Paper.background)
                } else {
                    connectButton
                }
            }
        } header: {
            CapsLabel("Snack before training")
        } footer: {
            footnote(snackNote)
        }
    }

    private var sleepSection: some View {
        Section {
            toggle(.sleep, Text("Remind me"))
            if book.isOn(.sleep) {
                time(Text("I go to bed now at", comment: "Reminders → Sleep: her bedtime these days."), \.sleepNow, "reminders.sleep.now")
                time(Text("I'd like to go at", comment: "Reminders → Sleep: the bedtime she wants."), \.sleepGoal, "reminders.sleep.goal")
                LabeledContent {
                    Text(verbatim: clock(book.bedtime.tonight))
                        .font(.inter(.semibold, size: 17, relativeTo: .body))
                        .foregroundStyle(Paper.ink)
                } label: {
                    label(Text("Tonight", comment: "Reminders → Sleep: the time of tonight's reminder."))
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("reminders.sleep.tonight")
                .listRowBackground(Paper.background)
            }
        } header: {
            CapsLabel("Sleep")
        } footer: {
            footnote(sleepNote)
        }
    }

    @ViewBuilder
    private var connectButton: some View {
        if calendar.access == .notAsked {
            Button {
                Task {
                    await calendar.requestAccess()
                }
            } label: {
                label(Text("Connect Apple Calendar"))
            }
            .accessibilityIdentifier("reminders.connectCalendar")
            .listRowBackground(Paper.background)
        } else {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                label(Text("Open Settings"))
            }
            .listRowBackground(Paper.background)
        }
    }

    // MARK: - Notes

    private var snackNote: Text {
        guard book.isOn(.snack) else {
            return Text("Looks for your training in Apple Calendar and reminds you before it to eat something small.")
        }
        switch calendar.access {
        case .allowed:
            if let next = book.nextTraining {
                return Text("Next: \(next.trimmedTitle), \(dayName(of: next.start)), \(EventClock.current.time(next.start)).", comment: "Reminders → Snack: the next training found, e.g. 'Next: Kick boxing, Tuesday 15 December, 19:30.'")
            }
            return Text("No training with these words in the next two weeks of your calendar.")
        case .notAsked:
            return Text("It needs your Apple Calendar to see when you train.")
        case .writeOnly, .denied, .restricted:
            return Text("To see your events here, allow full access to Danai's Calendar in the Settings app, under Privacy & Security → Calendars.")
        }
    }

    private var sleepNote: Text {
        guard book.isOn(.sleep) else {
            return Text("An evening reminder that comes 15 minutes earlier every 3 days, from the time you go to bed now to the one you'd like.")
        }
        let goal = clock(book.settings.sleepGoal)
        if let day = book.bedtime.goalDay {
            let date = dayName(of: day.midnight(in: gregorian).addingTimeInterval(12 * 3600))
            return Text("It comes 15 minutes earlier every 3 days. Goal: \(goal), \(date).", comment: "Reminders → Sleep: e.g. 'Goal: 1:00, Wednesday 6 January.'")
        }
        return Text("Every evening at \(goal).", comment: "Reminders → Sleep: the bedtime she wanted is reached, e.g. 'Every evening at 1:00.'")
    }

    // MARK: - Parts

    private func toggle(_ kind: ReminderKind, _ title: Text) -> some View {
        Toggle(isOn: Binding(get: { book.isOn(kind) }, set: { book.turn(kind, on: $0) })) {
            label(title)
        }
        .tint(Paper.ink)
        .accessibilityIdentifier("reminders.\(kind.rawValue)")
        .listRowBackground(Paper.background)
    }

    private func time(_ title: Text, _ path: WritableKeyPath<ReminderSettings, DayTime>, _ identifier: String) -> some View {
        let reference = PlannerDate(year: 2001, month: 1, day: 1).midnight(in: gregorian)
        return DatePicker(
            selection: Binding(
                get: { reference.addingTimeInterval(TimeInterval(book.settings[keyPath: path].minutes * 60)) },
                set: { date in
                    let parts = gregorian.dateComponents([.hour, .minute], from: date)
                    book.change { $0[keyPath: path] = DayTime(parts.hour ?? 0, parts.minute ?? 0) }
                }
            ),
            displayedComponents: .hourAndMinute
        ) {
            label(title)
        }
        .environment(\.locale, AppLocale.current)
        .environment(\.calendar, gregorian)
        .accessibilityIdentifier(identifier)
        .listRowBackground(Paper.background)
    }

    private func picker(_ title: Text, _ path: WritableKeyPath<ReminderSettings, Int>, _ choices: [Int], _ identifier: String) -> some View {
        Picker(selection: Binding(get: { book.settings[keyPath: path] }, set: { new in book.change { $0[keyPath: path] = new } })) {
            ForEach(choices, id: \.self) { minutes in
                Text(verbatim: Self.duration(minutes)).tag(minutes)
            }
        } label: {
            label(title)
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier(identifier)
        .listRowBackground(Paper.background)
    }

    private func label(_ text: Text) -> some View {
        text
            .font(.inter(.regular, size: 17, relativeTo: .body))
            .foregroundStyle(Paper.ink)
    }

    private func footnote(_ text: Text) -> some View {
        text
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(Paper.secondary)
    }

    private func saveWords() {
        book.setWords(words)
        words = book.words
    }

    // MARK: - Texts

    private var gregorian: Calendar { PlannerLocale.calendar(locale: AppLocale.current) }

    private func clock(_ time: DayTime) -> String {
        EventClock.current.time(hour: time.hour, minute: time.minute)
    }

    /// "Tuesday 15 December".
    private func dayName(of date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = AppLocale.current
        formatter.calendar = gregorian
        formatter.timeZone = gregorian.timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return formatter.string(from: date)
    }

    /// "30 minutes", "1 hour", "1½ hours", "2 hours".
    static func duration(_ minutes: Int) -> String {
        switch minutes {
        case 60: String(localized: "1 hour", comment: "Reminders: an interval.")
        case 90: String(localized: "1½ hours", comment: "Reminders: an interval.")
        case 120: String(localized: "2 hours", comment: "Reminders: an interval.")
        case 180: String(localized: "3 hours", comment: "Reminders: an interval.")
        default: String(localized: "\(minutes) minutes", comment: "Reminders: an interval, e.g. '30 minutes'.")
        }
    }
}
