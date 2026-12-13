import PlannerCore
import SwiftUI

/// Settings → Habits: the small boxes under the notes of the week page, which she ticks with
/// the Pencil. On or off, their names and their order, with this week's page as it will look.
struct HabitsSettingsView: View {
    let settings: SettingsBook

    private struct Row: Identifiable, Equatable {
        let id = UUID()
        var name: String
    }

    /// What is being typed; kept when a field is left.
    @State private var rows: [Row] = []
    @FocusState private var typing: UUID?

    var body: some View {
        let habits = settings.settings.habits
        List {
            Section {
                Toggle(isOn: Binding(get: { habits.on }, set: { turn($0) })) {
                    Text("Habits on the week page")
                        .font(.inter(.regular, size: 17, relativeTo: .body))
                        .foregroundStyle(Paper.ink)
                }
                .tint(Paper.ink)
                .accessibilityIdentifier("habits.on")
                .listRowBackground(Paper.background)
            } footer: {
                footnote(Text("A small box for every day, at the bottom of the week's notes. Tick it with your Pencil."))
            }

            if habits.on {
                namesSection
                Section {
                    preview(habits)
                        .listRowBackground(Paper.fill)
                }
            }
        }
        .listStyle(.insetGrouped)
        .textCase(nil)
        .scrollContentBackground(.hidden)
        .background(Paper.fill)
        .navigationTitle(Text("Habits"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if habits.on {
                ToolbarItem(placement: .primaryAction) {
                    EditButton()
                        .font(.inter(.medium, size: 17, relativeTo: .body))
                        .accessibilityIdentifier("habits.edit")
                }
            }
        }
        .onAppear(perform: load)
        .onDisappear(perform: save)
        .onChange(of: typing) { _, _ in save() }
    }

    private var namesSection: some View {
        Section {
            ForEach($rows) { $row in
                TextField(text: $row.name, prompt: Text("Name of the habit")) {
                    Text("Name of the habit")
                }
                .font(.inter(.regular, size: 17, relativeTo: .body))
                .foregroundStyle(Paper.ink)
                .submitLabel(.done)
                .focused($typing, equals: row.id)
                .accessibilityIdentifier("habits.name")
                .listRowBackground(Paper.background)
            }
            .onDelete { offsets in
                rows.remove(atOffsets: offsets)
                save()
            }
            .onMove { from, to in
                rows.move(fromOffsets: from, toOffset: to)
                save()
            }
            if rows.count < HabitSettings.maxCount {
                button(Text("Add a habit"), identifier: "habits.add") {
                    let row = Row(name: "")
                    rows.append(row)
                    Task {
                        // Once the new field is on screen.
                        try? await Task.sleep(for: .milliseconds(80))
                        typing = row.id
                    }
                }
            }
            if settings.settings.habits.names != nil {
                button(Text("Back to the first four"), identifier: "habits.reset") {
                    typing = nil
                    rows = PlannerPageContent.usualHabits.map { Row(name: $0) }
                    save()
                }
            }
        } header: {
            CapsLabel("Habits")
        } footer: {
            footnote(Text("Up to 6. If you change the order, what you have already ticked stays on its line."))
        }
    }

    /// This week's page, as it will look.
    private func preview(_ habits: HabitSettings) -> some View {
        let today = PlannerDate(date: AppClock.now, calendar: PlannerLocale.calendar(locale: AppLocale.current))
        let week = PlannerWeek(containing: today, firstWeekday: settings.settings.firstWeekday)
        return PrintedPage(
            template: WeekPageTemplate.make(
                week: week, locale: AppLocale.current, labels: PlannerPageContent.weekLabels, today: today,
                habits: habits.printed(on: week, usual: PlannerPageContent.usualHabits)
            ),
            look: settings.settings.look, width: 280
        )
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Preview of the week page"))
        .accessibilityIdentifier("habits.preview")
    }

    private func button(_ title: Text, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title
                .font(.inter(.regular, size: 17, relativeTo: .body))
                .foregroundStyle(Paper.ink)
        }
        .accessibilityIdentifier(identifier)
        .listRowBackground(Paper.background)
    }

    private func footnote(_ text: Text) -> some View {
        text
            .font(.inter(.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(Paper.secondary)
    }

    // MARK: - Keeping

    private func load() {
        rows = (settings.settings.habits.names ?? PlannerPageContent.usualHabits).map { Row(name: $0) }
    }

    private func turn(_ on: Bool) {
        var habits = settings.settings.habits
        habits.on = on
        settings.setHabits(habits)
    }

    /// Names without text are left out; the app's own four are kept as "the app's", so that
    /// they follow the app's language.
    private func save() {
        guard !rows.isEmpty || settings.settings.habits.names != nil else { return }
        var habits = settings.settings.habits
        let names = HabitSettings.valid(rows.map(\.name))
        habits.names = names == PlannerPageContent.usualHabits ? nil : names
        guard habits != settings.settings.habits else { return }
        settings.setHabits(habits)
    }
}
