import CoreGraphics
import Foundation

/// The small habits she ticks with the Pencil on the week page (Settings → Habits): a grid
/// of boxes at the bottom of the notes, a line per habit and a column per day. Off at first.
public struct HabitSettings: Codable, Sendable, Equatable {
    public var on: Bool
    /// The first day that shows them: the week in which she turned them on. Older week pages
    /// stay as they were, with their notes written all the way down.
    public var since: PlannerDate?
    /// Her own habits, in order; `nil`: the app's, in the app's language.
    public var names: [String]?

    public static let maxCount = 6
    public static let maxLength = 40

    public init(on: Bool = false, since: PlannerDate? = nil, names: [String]? = nil) {
        self.on = on
        self.since = since
        self.names = names.map(Self.valid)
    }

    private enum CodingKeys: String, CodingKey {
        case on, since, names
    }

    /// Anything missing or unreadable is the default.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            on: (try? values.decodeIfPresent(Bool.self, forKey: .on)) ?? false,
            since: try? values.decodeIfPresent(PlannerDate.self, forKey: .since),
            names: try? values.decodeIfPresent([String].self, forKey: .names)
        )
    }

    /// On one line each, without empty ones, at most `maxCount`.
    public static func valid(_ names: [String]) -> [String] {
        let clean = names.map { name in
            String(name.split(whereSeparator: \.isNewline).joined(separator: " ")
                .trimmingCharacters(in: .whitespaces).prefix(maxLength))
        }
        return Array(clean.filter { !$0.isEmpty }.prefix(maxCount))
    }

    /// The habits a week page prints: none when they are off, or on weeks before them.
    public func printed(on week: PlannerWeek, usual: [String]) -> [String] {
        guard on, since.map({ week.end >= $0 }) ?? true else { return [] }
        return names ?? Self.valid(usual)
    }
}

/// Where the habits go on a week page: the last lines of the notes box.
public struct HabitGrid: Sendable, Equatable {
    public struct Row: Sendable, Equatable {
        /// The whole line.
        public let frame: CGRect
        /// Room for the habit's name.
        public let name: CGRect
        /// A box per day, in the order of the week.
        public let boxes: [CGRect]
    }

    static let columnWidth: CGFloat = 34
    static let boxSize: CGFloat = 20

    /// Heading and lines.
    public let frame: CGRect
    /// The line with HABITS and the names of the days.
    public let header: CGRect
    public let rows: [Row]

    /// The middle of a day's column.
    public func columnCenter(_ day: Int) -> CGFloat {
        header.maxX - Self.columnWidth * (CGFloat(6 - day) + 0.5)
    }

    /// `nil` without habits. `notes` is the notes box of a week page: its last lines are used,
    /// so at least one is left to write on.
    init?(count: Int, notes: WeekPageLayout.Box) {
        guard count > 0, count + 1 < notes.lines.count else { return nil }
        let lines = notes.lines.suffix(count + 1)
        guard let first = lines.first, let last = lines.last else { return nil }
        header = first
        frame = first.union(last)
        let namesWidth = first.width - Self.columnWidth * 7
        rows = lines.dropFirst().map { line in
            Row(
                frame: line,
                name: CGRect(x: line.minX, y: line.minY, width: namesWidth, height: line.height),
                boxes: (0..<7).map { day in
                    let center = first.maxX - Self.columnWidth * (CGFloat(6 - day) + 0.5)
                    return CGRect(x: center - Self.boxSize / 2, y: line.midY - Self.boxSize / 2, width: Self.boxSize, height: Self.boxSize)
                }
            )
        }
    }
}

enum HabitPrinter {
    static let nameSize: CGFloat = 12.5
    static let daySize: CGFloat = 8.5

    /// HABITS, the days (today's darker), a strong rule, and a line of boxes per habit.
    static func shapes(
        _ grid: HabitGrid, habits: [String], label: String, dayNames: [String], todayColumn: Int?
    ) -> [TemplateShape] {
        var shapes: [TemplateShape] = []
        // As high over its rule as the headers of the boxes.
        let middle = grid.header.maxY - WeekPageLayout.headerTextLift + 2
        shapes.append(.text(TemplateText(
            label, font: .semibold, size: WeekPageLayout.labelSize, tracking: Tracking.label, tone: .label,
            anchor: CGPoint(x: grid.header.minX, y: TemplateText.baseline(centeredOn: middle, size: WeekPageLayout.labelSize))
        )))
        for (day, name) in dayNames.prefix(7).enumerated() {
            let isToday = day == todayColumn
            shapes.append(.text(TemplateText(
                name, font: isToday ? .bold : .semibold, size: daySize, tracking: 0.4, tone: isToday ? .ink : .label,
                anchor: CGPoint(x: grid.columnCenter(day) + 0.2, y: TemplateText.baseline(centeredOn: middle, size: daySize)),
                alignment: .center
            )))
        }
        shapes.append(.line(
            from: CGPoint(x: grid.header.minX, y: grid.header.maxY), to: CGPoint(x: grid.header.maxX, y: grid.header.maxY),
            width: Stroke.listTop, tone: .border
        ))
        for (row, habit) in zip(grid.rows, habits) {
            shapes.append(.text(fitted(TemplateText(
                habit, font: .medium, size: nameSize, tone: .text,
                anchor: CGPoint(x: row.name.minX, y: TemplateText.baseline(centeredOn: row.name.midY, size: nameSize))
            ), width: row.name.width - 8)))
            for box in row.boxes {
                shapes.append(.rect(box, fill: nil, stroke: .label, lineWidth: Stroke.mark, cornerRadius: 2.5))
            }
        }
        return shapes
    }

    /// A long name ends in "…".
    static func fitted(_ text: TemplateText, width: CGFloat) -> TemplateText {
        guard TemplateRenderer.width(of: text) > width else { return text }
        var shorter = text
        var letters = Substring(text.string)
        while !letters.isEmpty {
            letters = letters.dropLast()
            shorter.string = letters.trimmingCharacters(in: .whitespaces) + "…"
            if TemplateRenderer.width(of: shorter) <= width { break }
        }
        return shorter
    }
}
