import PlannerCore
import SwiftUI
import UIKit

/// The first launch, and only that: three quiet screens over the planner's own pages.
enum Intro {
    static let seenKey = "DCIntroSeen"

    /// Nothing saved on this device yet and never shown. Asked at launch, before the app's
    /// books create their folders; someone who already writes in the app never sees it.
    @MainActor
    static func shouldShow() -> Bool {
        #if DEBUG
        if let asked = LaunchOptions.intro { return asked }
        #endif
        guard !UserDefaults.standard.bool(forKey: seenKey) else { return false }
        let used = [InkLibrary.defaultFolder, ListsFolder.url, BirthdayBook.defaultFolder].contains { folder in
            !((try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []).isEmpty
        }
        if used { markSeen() }
        return !used
    }

    static func markSeen() {
        UserDefaults.standard.set(true, forKey: seenKey)
    }
}

/// Each screen is a piece of a real page, as wide as the screen, on which ink draws itself;
/// under it a big title and one sentence.
struct IntroView: View {
    /// The iPad writes; the iPhone shows what was written.
    let writes: Bool
    let onDone: () -> Void
    @State private var step = 0

    private static let stepCount = 3

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                IntroHero(step: step, topInset: proxy.safeAreaInsets.top)
                    .id(step)
                    .transition(.opacity)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .accessibilityHidden(true)
                words
                    .id(step)
                    .transition(.opacity)
                    .frame(minHeight: proxy.size.height * 0.22)
                footer
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(Paper.background.ignoresSafeArea())
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                move(by: value.translation.width < 0 ? 1 : -1, closes: false)
            }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("intro")
    }

    private var words: some View {
        VStack(spacing: 12) {
            title
                .font(.inter(.regular, size: writes ? 44 : 30, relativeTo: .largeTitle))
                .tracking(-0.6)
                .foregroundStyle(Paper.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("intro.title.\(step + 1)")
            sentence
                .font(.inter(.regular, size: 17, relativeTo: .body))
                .foregroundStyle(Paper.tabLabel)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 680)
        .padding(.horizontal, 28)
        .padding(.top, 20)
        .frame(maxWidth: .infinity)
    }

    private var title: Text {
        switch step {
        case 0: writes ? Text("Write like on paper") : Text("Your pages, with you")
        case 1: Text("A sketch, any time")
        default: Text("Every day has its own page")
        }
    }

    private var sentence: Text {
        switch step {
        case 0:
            writes
                ? Text("Apple Pencil writes. Your finger scrolls and opens pages.")
                : Text("What you write on your iPad with Apple Pencil is here too, through your iCloud.")
        case 1:
            writes
                ? Text("Tap \(Image(systemName: "pencil.tip.crop.circle.badge.plus")) at the top of the page for a blank sheet.")
                : Text("Your iPad sketches are in the Journal tab.")
        default:
            Text("Press and hold a day to open it.")
        }
    }

    private var footer: some View {
        HStack {
            HStack(spacing: 10) {
                ForEach(0..<Self.stepCount, id: \.self) { index in
                    Circle()
                        .fill(index == step ? Paper.ink : Paper.hairline)
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityHidden(true)
            Spacer()
            Button {
                move(by: 1, closes: true)
            } label: {
                (step == Self.stepCount - 1 ? Text("Start") : Text("Next"))
                    .font(.inter(.semibold, size: 17, relativeTo: .body))
                    .foregroundStyle(Paper.ink)
                    .padding(.vertical, 14)
                    .padding(.leading, 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("intro.next")
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 12)
    }

    private func move(by offset: Int, closes: Bool) {
        let next = step + offset
        if next >= Self.stepCount {
            if closes { onDone() }
        } else if next >= 0 {
            withAnimation(.easeInOut(duration: 0.3)) { step = next }
        }
    }
}

// MARK: - The page and its ink

/// A piece of a page, drawn by the same renderer as the pages, with strokes that draw
/// themselves one after the other (all there at once with Reduce Motion).
private struct IntroHero: View {
    let step: Int
    /// The status bar, over the top of the page.
    let topInset: CGFloat
    @State private var drawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let scene = IntroScene(step: step, size: proxy.size, topInset: topInset)
            ZStack(alignment: .topLeading) {
                if let template = scene.template {
                    Image(uiImage: scene.image(of: template))
                }
                ForEach(Array(scene.strokes.enumerated()), id: \.offset) { index, stroke in
                    stroke.path
                        .applying(scene.transform)
                        .trim(from: 0, to: drawn ? 1 : 0)
                        .stroke(stroke.color, style: StrokeStyle(lineWidth: stroke.width * scene.scale, lineCap: .round, lineJoin: .round))
                        // A round cap would show a dot where a stroke has not begun.
                        .opacity(drawn ? 1 : 0)
                        .animation(
                            reduceMotion ? nil : .easeInOut(duration: stroke.duration).delay(0.35 + scene.delay(before: index)),
                            value: drawn
                        )
                }
            }
        }
        .onAppear { drawn = true }
    }
}

/// What a screen of the introduction shows: which piece of which page, and the ink on it,
/// in canvas units (1000 x 1400).
@MainActor
private struct IntroScene {
    struct Stroke {
        let path: Path
        let color: Color
        let width: CGFloat
        let duration: Double
    }

    let template: PageTemplate?
    let strokes: [Stroke]
    let size: CGSize
    /// The top left corner of the piece, and points per canvas unit.
    let origin: CGPoint
    let scale: CGFloat
    /// Left white at the top, where a piece from the middle of a page would run under the clock.
    let blankTop: CGFloat

    init(step: Int, size: CGSize, topInset: CGFloat) {
        self.size = size
        let ratio = size.height > 0 ? size.width / size.height : 1
        let locale = AppLocale.current
        let today = PlannerDate(date: AppClock.now, calendar: PlannerLocale.calendar(locale: locale))
        let month = today.yearMonth
        let layout = MonthPageLayout(month: month, firstWeekday: WeekStart.first)
        /// The middle of a cell, a little lower than its number.
        func cell(_ row: Int, _ column: Int) -> CGPoint {
            let frame = layout.weeks[row][column].frame
            return CGPoint(x: frame.midX, y: frame.midY + 8)
        }
        func place(_ lines: [[CGPoint]], at point: CGPoint, color: Int, width: CGFloat) -> [Stroke] {
            lines.map { line in
                let moved = line.map { CGPoint(x: $0.x + point.x, y: $0.y + point.y) }
                let length = zip(moved, moved.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
                return Stroke(
                    path: IntroInk.smooth(moved), color: InkPalette.colors[color].swiftUIColor, width: width,
                    duration: min(0.7, max(0.08, length / 700))
                )
            }
        }
        // No day is marked as today: the ink is what one should look at.
        func monthPage() -> PageTemplate {
            MonthPageTemplate.make(
                month: month, firstWeekday: WeekStart.first, locale: locale, labels: PlannerPageContent.labels,
                today: nil
            )
        }
        let pink = 0, black = 1, blue = 3

        let width: CGFloat
        switch step {
        case 0:
            template = monthPage()
            width = min(1000, max(ratio < 1 ? 640 : 760, 500 * ratio))
            // The page's first line (the year) sits just under the status bar.
            origin = CGPoint(x: width == 1000 ? 0 : 30, y: 44 - (topInset + 16) * width / max(1, size.width))
            let start = cell(2, 1)
            blankTop = 0
            let title = place(IntroInk.wave, at: CGPoint(x: 52, y: 122), color: pink, width: 4)
                + place(IntroInk.star, at: cell(0, 4), color: black, width: 4)
            // On a wide screen only the first week is all there: nothing is drawn lower.
            strokes = ratio > 1.3
                ? title
                    + place(IntroInk.heart, at: CGPoint(x: 112, y: 200), color: pink, width: 5)
                    + place(IntroInk.sun, at: cell(0, 6), color: black, width: 4)
                : title
                    + place(IntroInk.heart, at: cell(1, 2), color: pink, width: 5)
                    + place(IntroInk.sun, at: cell(1, 5), color: black, width: 4)
                    + place(IntroInk.arrow, at: CGPoint(x: start.x - 36, y: start.y), color: blue, width: 4.5)
        case 1:
            template = nil
            blankTop = 0
            width = max(620, 860 * ratio)
            origin = CGPoint(x: 505 - width / 2, y: 645 - width / ratio / 2)
            strokes = place(IntroInk.tulips, at: .zero, color: black, width: 5)
        default:
            template = monthPage()
            width = min(560, max(330, 300 * ratio))
            let frame = layout.weeks[1][3].frame
            let day = CGPoint(x: frame.minX + MonthPageLayout.dayNumberOffset.x, y: frame.minY + MonthPageLayout.dayNumberOffset.y)
            // From the names of the days down, under the status bar.
            blankTop = topInset
            origin = CGPoint(x: day.x - width * 0.42, y: layout.weeks[0][0].frame.minY - 40 - topInset * width / max(1, size.width))
            strokes = place(IntroInk.ring, at: day, color: pink, width: 3.2)
        }
        scale = size.width / width
    }

    var transform: CGAffineTransform {
        CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: -origin.x, y: -origin.y)
    }

    func delay(before index: Int) -> Double {
        strokes.prefix(index).reduce(0) { $0 + $1.duration * 0.8 }
    }

    func image(of template: PageTemplate) -> UIImage {
        guard size.width > 0, size.height > 0 else { return UIImage() }
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            context.cgContext.clip(to: CGRect(x: 0, y: blankTop, width: size.width, height: size.height - blankTop))
            context.cgContext.concatenate(transform)
            TemplateRenderer.draw(template, in: context.cgContext)
        }
    }
}

/// Little drawings by hand, as the points the pen went through.
private enum IntroInk {
    static let heart = lines([
        [0, -8, -7, -21, -21, -23, -29, -11, -24, 5, -11, 19, 2, 31],
        [0, -8, 8, -22, 22, -22, 28, -9, 22, 7, 11, 20, 1, 32],
    ])
    static let star = lines([[-19, 22, 0, -27, 17, 23, -25, -7, 26, -9, -19, 23]])
    static let sun = lines([
        [14, -3, 9, -13, -3, -15, -13, -8, -14, 4, -6, 14, 6, 14, 14, 5, 13, -6],
        [22, -3, 33, -5], [17, -18, 25, -27], [-1, -25, -2, -36], [-19, -17, -27, -25],
        [-23, 1, -34, 2], [-17, 18, -25, 26], [1, 24, 2, 35], [18, 16, 26, 24],
    ])
    static let arrow = lines([[0, 0, 68, -5, 153, 3, 255, -3, 340, 1], [324, -12, 340, 1, 323, 13]])
    static let wave = lines([[0, 0, 22, -9, 44, 4, 66, -8, 88, 5, 110, -7, 132, 4, 150, -3]])
    static let ring = lines([[15, -16, -2, -22, -18, -12, -21, 6, -8, 20, 11, 19, 23, 6, 20, -12, 6, -23, -11, -21]])
    /// A vase of tulips, around the middle of a sketch page.
    static let tulips = lines([
        [418, 690, 424, 742, 404, 806, 392, 876, 408, 944, 452, 972, 512, 976, 566, 968, 602, 936, 612, 872, 598, 802, 580, 742, 586, 688],
        [414, 690, 458, 702, 508, 704, 556, 700, 590, 686, 548, 676, 498, 674, 448, 678, 416, 690],
        [398, 850, 452, 868, 508, 872, 562, 866, 608, 848],
        [498, 690, 500, 600, 492, 520, 496, 438],
        [496, 438, 462, 424, 450, 386, 458, 340, 470, 312, 484, 346, 497, 300, 512, 344, 530, 310, 541, 344, 544, 388, 530, 424, 496, 438],
        [470, 314, 472, 362, 486, 402], [529, 312, 524, 364, 508, 404],
        [470, 690, 452, 610, 418, 540, 390, 486],
        [390, 486, 352, 490, 326, 462, 318, 424, 316, 388, 342, 408, 344, 366, 374, 396, 390, 364, 406, 404, 412, 448, 390, 486],
        [342, 410, 356, 444, 378, 466],
        [530, 690, 552, 612, 590, 552, 612, 506],
        [612, 506, 588, 472, 590, 430, 608, 396, 626, 422, 648, 380, 660, 420, 690, 400, 688, 440, 674, 480, 646, 504, 612, 506],
        [627, 424, 622, 458, 618, 482], [659, 422, 650, 458, 634, 488],
        [496, 610, 530, 580, 552, 530, 556, 490, 526, 520, 504, 560, 498, 608],
        [456, 630, 420, 622, 380, 596, 356, 566, 398, 574, 436, 596, 456, 628],
        [250, 978, 360, 984, 440, 980], [580, 980, 680, 986, 764, 978],
    ])

    /// Points written as x, y, x, y…
    private static func lines(_ numbers: [[CGFloat]]) -> [[CGPoint]] {
        numbers.map { line in
            stride(from: 0, to: line.count - 1, by: 2).map { CGPoint(x: line[$0], y: line[$0 + 1]) }
        }
    }

    /// A smooth line through the points (Catmull-Rom).
    static func smooth(_ points: [CGPoint]) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for index in 0..<(points.count - 1) {
                let before = points[max(0, index - 1)], from = points[index]
                let to = points[index + 1], after = points[min(points.count - 1, index + 2)]
                path.addCurve(
                    to: to,
                    control1: CGPoint(x: from.x + (to.x - before.x) / 6, y: from.y + (to.y - before.y) / 6),
                    control2: CGPoint(x: to.x - (after.x - from.x) / 6, y: to.y - (after.y - from.y) / 6)
                )
            }
        }
    }
}
