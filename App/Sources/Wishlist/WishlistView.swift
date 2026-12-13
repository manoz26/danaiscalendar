import PhotosUI
import PlannerCore
import SwiftUI
import UIKit

/// The wishlist ("Λίστα επιθυμιών"), from the heart on the To Buy page: square pictures,
/// newest first, and a + that opens the system's photo picker (several photos at once).
/// The picker needs no permission: the app sees only the photos she picks, and copies
/// them. Tap a photo for the whole screen; hold one to delete it. Photos keep their
/// colours; everything around them is black and white.
///
/// The food ("Φαγητό", from the fork and knife in the top bar) is the same screen with the
/// photos under their days, and bigger.
struct WishlistView: View {
    let book: WishlistBook
    /// Inside the iPhone's Lists tab (not a sheet): no title and no Done.
    var embedded = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var picked: [PhotosPickerItem] = []
    @State private var viewing: WishlistPhoto?
    @State private var pendingDelete: WishlistPhoto?

    var body: some View {
        let photos = book.photos
        NavigationStack {
            ScrollView {
                if photos.isEmpty && book.adding == 0 {
                    emptyState
                } else if book.album == .food {
                    foodDays
                } else {
                    LazyVGrid(columns: columns, spacing: spacing) {
                        ForEach(0..<book.adding, id: \.self) { _ in
                            addingCell
                        }
                        ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                            cell(photo, number: index + 1)
                        }
                    }
                    .padding(spacing)
                }
            }
            .background(Paper.fill)
            .navigationTitle(Text(verbatim: embedded ? "" : book.album.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    picker {
                        Image(systemName: "plus")
                            .font(.system(size: 19, weight: .semibold))
                    }
                    .accessibilityLabel(Text("Add photos"))
                    .accessibilityIdentifier("\(prefix).add")
                }
                if !embedded {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            dismiss()
                        } label: {
                            Text("Done")
                                .font(.inter(.semibold, size: 17, relativeTo: .body))
                        }
                        .accessibilityIdentifier("\(prefix).done")
                    }
                }
            }
            .confirmationDialog(
                Text("Delete this photo?"),
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible,
                presenting: pendingDelete
            ) { photo in
                Button {
                    book.delete(photo.id)
                } label: {
                    Text("Delete")
                }
                .accessibilityIdentifier("\(prefix).confirmDelete")
                Button(role: .cancel) {
                } label: {
                    Text("Cancel")
                }
            } message: { _ in
                Text("It is deleted from the app only, not from your photo library.")
            }
        }
        .tint(Paper.ink)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task {
                await book.add(items)
            }
        }
        .fullScreenCover(item: $viewing) { photo in
            WishlistPhotoViewer(book: book, start: photo.id)
        }
        .alert(
            Text("Some photos could not be added."),
            isPresented: Binding(get: { book.failedToAdd > 0 && book.adding == 0 }, set: { if !$0 { book.failedToAdd = 0 } })
        ) {
            Button {
            } label: {
                Text("OK")
            }
        }
    }

    // MARK: - Parts

    /// Of the identifiers: "wishlist" or "food".
    private var prefix: String { book.album.rawValue }
    private var compact: Bool { sizeClass == .compact }
    private var spacing: CGFloat { compact ? 4 : 8 }

    /// The food's photos under their days: big squares, the newest day on top.
    private var foodDays: some View {
        let days = book.days
        let today = PlannerDate(date: AppClock.now, calendar: PlannerLocale.calendar(locale: AppLocale.current))
        let numbers = Dictionary(uniqueKeysWithValues: book.photos.enumerated().map { ($0.element.id, $0.offset + 1) })
        return LazyVGrid(columns: foodColumns, alignment: .leading, spacing: spacing) {
            if book.adding > 0 {
                Section {
                    ForEach(0..<book.adding, id: \.self) { _ in
                        addingCell
                    }
                }
            }
            ForEach(days) { day in
                Section {
                    ForEach(day.photos) { photo in
                        cell(photo, number: numbers[photo.id] ?? 0)
                    }
                } header: {
                    Text(verbatim: FoodDayTitle.text(for: day.date, today: today, locale: AppLocale.current))
                        .font(.inter(.semibold, size: 20, relativeTo: .title3))
                        .foregroundStyle(Paper.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, compact ? 12 : 8)
                        .padding(.top, 22)
                        .padding(.bottom, 8)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("food.day.\(day.date)")
                }
            }
        }
        .padding(.horizontal, compact ? 0 : 12)
        .padding(.bottom, 24)
    }

    private var foodColumns: [GridItem] {
        [GridItem(.adaptive(minimum: compact ? 160 : 200, maximum: 420), spacing: spacing)]
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: compact ? 104 : 170, maximum: 260), spacing: spacing)]
    }

    /// The system's photo picker: images only, several at once, the original files.
    private func picker<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        PhotosPicker(
            selection: $picked, maxSelectionCount: 50, selectionBehavior: .ordered,
            matching: .images, preferredItemEncoding: .current, label: label
        )
    }

    /// A big + and one line of text.
    private var emptyState: some View {
        VStack(spacing: 18) {
            picker {
                Image(systemName: "plus")
                    .font(.system(size: 46, weight: .light))
                    .foregroundStyle(Paper.ink)
                    .frame(width: 128, height: 128)
                    .background(Paper.background)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(Paper.ink, style: StrokeStyle(lineWidth: 1.5, dash: [7, 5]))
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("Add photos"))
            .accessibilityIdentifier("\(prefix).empty.add")
            emptyText
                .font(.inter(.regular, size: 16, relativeTo: .body))
                .foregroundStyle(Paper.secondary)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("\(prefix).empty")
        }
        .frame(maxWidth: 420)
        .padding(.vertical, 80)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }

    private var emptyText: Text {
        switch book.album {
        case .wishlist: Text("Add photos of things you'd like to buy.")
        case .food: Text("Add photos of what you eat. Each one goes to its day.")
        }
    }

    /// A photo still being prepared.
    private var addingCell: some View {
        Paper.background
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                ProgressView()
                    .tint(Paper.ink)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Adding photos…"))
            .accessibilityIdentifier("\(prefix).adding")
    }

    private func cell(_ photo: WishlistPhoto, number: Int) -> some View {
        Button {
            viewing = photo
        } label: {
            Paper.background
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    WishlistThumbnail(book: book, photo: photo)
                }
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Photo \(number)"))
        .accessibilityIdentifier("\(prefix).cell")
        .contextMenu {
            Button {
                pendingDelete = photo
            } label: {
                Label("Delete photo", systemImage: "trash")
            }
        }
    }
}

extension PhotoAlbum {
    /// The name of its screen.
    var title: String {
        switch self {
        case .wishlist: String(localized: "Wishlist", comment: "The wishlist: photos of things she would like to buy. Button on the To Buy page (printed in capitals) and title of its screen.")
        case .food: String(localized: "Food", comment: "The photos of what she eats, day by day: top bar button, iPhone list and title of the screen.")
        }
    }
}

/// "Today", "Yesterday", "Friday 11 December" (with the year when it is another one).
enum FoodDayTitle {
    static func text(for date: PlannerDate, today: PlannerDate, locale: Locale) -> String {
        if date == today { return String(localized: "Today") }
        if date == today.adding(days: -1) {
            return String(localized: "Yesterday", comment: "Food: the photos of yesterday, under this title.")
        }
        let calendar = PlannerLocale.calendar(locale: locale)
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(date.year == today.year ? "EEEEdMMMM" : "EEEEdMMMMy")
        let text = formatter.string(from: date.midnight(in: calendar).addingTimeInterval(12 * 3600))
        return text.prefix(1).uppercased(with: locale) + text.dropFirst()
    }
}

/// A photo's small square picture, filled edge to edge.
private struct WishlistThumbnail: View {
    let book: WishlistBook
    let photo: WishlistPhoto
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            } else {
                Paper.fill
            }
        }
        .task(id: photo.id) {
            image = await book.thumbnail(of: photo)
        }
    }
}

// MARK: - Whole screen

/// One photo on the whole screen: swipe to the next or previous one, pinch (or tap twice)
/// to zoom, the bin to delete it (with a confirmation).
struct WishlistPhotoViewer: View {
    let book: WishlistBook

    @Environment(\.dismiss) private var dismiss
    @State private var current: UUID
    @State private var confirmDelete = false

    init(book: WishlistBook, start: UUID) {
        self.book = book
        _current = State(initialValue: start)
    }

    private var prefix: String { book.album.rawValue }

    var body: some View {
        let photos = book.photos
        let index = photos.firstIndex { $0.id == current } ?? 0
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Paper.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close"))
                .accessibilityIdentifier("\(prefix).viewer.close")

                Spacer()
                VStack(spacing: 2) {
                    if let day = dayTitle(photos, index) {
                        Text(verbatim: day)
                            .font(.inter(.semibold, size: 15, relativeTo: .subheadline))
                            .foregroundStyle(Paper.ink)
                            .lineLimit(1)
                            .accessibilityIdentifier("\(prefix).viewer.day")
                    }
                    Text(verbatim: "\(index + 1) / \(photos.count)")
                        .font(.inter(.semibold, size: book.album == .food ? 12 : 15, relativeTo: .subheadline))
                        .foregroundStyle(book.album == .food ? Paper.secondary : Paper.ink)
                        .monospacedDigit()
                        .accessibilityLabel(Text("Photo \(index + 1) of \(photos.count)"))
                        .accessibilityValue(Text(verbatim: "\(index + 1)/\(photos.count)"))
                        .accessibilityIdentifier("\(prefix).viewer.position")
                }
                Spacer()

                Button {
                    confirmDelete = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 19, weight: .regular))
                        .foregroundStyle(Paper.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Delete photo"))
                .accessibilityIdentifier("\(prefix).viewer.delete")
                .confirmationDialog(Text("Delete this photo?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button {
                        delete(at: index, in: photos)
                    } label: {
                        Text("Delete")
                    }
                    .accessibilityIdentifier("\(prefix).confirmDelete")
                    Button(role: .cancel) {
                    } label: {
                        Text("Cancel")
                    }
                } message: {
                    Text("It is deleted from the app only, not from your photo library.")
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 52)

            TabView(selection: $current) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { number, photo in
                    ZoomablePhoto(book: book, photo: photo)
                        .tag(photo.id)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("Photo \(number + 1) of \(photos.count)"))
                        .accessibilityAddTraits(.isImage)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .accessibilityIdentifier("\(prefix).viewer")
        }
        .background(Paper.background.ignoresSafeArea())
        .tint(Paper.ink)
        .onChange(of: photos.isEmpty) { _, empty in
            if empty { dismiss() }
        }
    }

    /// Food: the day of the photo on screen.
    private func dayTitle(_ photos: [WishlistPhoto], _ index: Int) -> String? {
        guard book.album == .food, photos.indices.contains(index) else { return nil }
        let calendar = PlannerLocale.calendar(locale: AppLocale.current)
        let photo = photos[index]
        return FoodDayTitle.text(
            for: photo.day ?? PlannerDate(date: photo.created, calendar: calendar),
            today: PlannerDate(date: AppClock.now, calendar: calendar), locale: AppLocale.current
        )
    }

    /// Deletes the photo on screen and shows the next one (or the one before; none: closes).
    private func delete(at index: Int, in photos: [WishlistPhoto]) {
        guard photos.indices.contains(index) else { return }
        let deleted = photos[index].id
        let neighbor = photos.indices.contains(index + 1) ? photos[index + 1] : photos.indices.contains(index - 1) ? photos[index - 1] : nil
        if let neighbor {
            current = neighbor.id
        }
        book.delete(deleted)
        if neighbor == nil {
            dismiss()
        }
    }
}

/// A photo that loads its whole picture when it comes on screen.
private struct ZoomablePhoto: View {
    let book: WishlistBook
    let photo: WishlistPhoto
    @State private var image: UIImage?

    var body: some View {
        ZoomableImage(image: image)
            .overlay {
                if image == nil {
                    ProgressView()
                        .tint(Paper.ink)
                }
            }
            .task(id: photo.id) {
                image = await book.image(of: photo)
            }
    }
}

/// Pinch to zoom (1× to 4×) and tap twice to zoom in or out, with UIKit's own scroll view.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage?

    func makeUIView(context: Context) -> ZoomingImageView {
        ZoomingImageView()
    }

    func updateUIView(_ view: ZoomingImageView, context: Context) {
        view.setImage(image)
    }
}

final class ZoomingImageView: UIScrollView, UIScrollViewDelegate {
    private let imageView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 4
        bouncesZoom = true
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        backgroundColor = .white
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        addSubview(imageView)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func setImage(_ image: UIImage?) {
        guard imageView.image !== image else { return }
        imageView.image = image
        setZoomScale(1, animated: false)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Not zoomed: the photo fits the screen (also after turning the iPad).
        if zoomScale <= minimumZoomScale {
            imageView.frame = bounds
            contentSize = bounds.size
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    @objc private func doubleTapped(_ recognizer: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let point = recognizer.location(in: imageView)
            let scale: CGFloat = 2.5
            let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }
}
