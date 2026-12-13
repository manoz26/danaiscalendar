import Foundation
import Observation
import PhotosUI
import PlannerCore
import SwiftUI
import UIKit

/// One of the app's two albums (`PhotoAlbum`): the wishlist ("Λίστα επιθυμιών"), photos of
/// things she would like to buy, newest first; and the food ("Φαγητό"), photos of what she
/// ate, day by day. Each photo is the app's own copy (`Application Support/Wishlist/<id>.jpg`
/// or `Food/<id>.jpg`, see `WishlistStore`), listed in `Lists/wishlist.json` or `food.json`.
/// Photos are prepared off the main thread; the list is saved after each change like the
/// other lists.
///
/// The photos are the user's content: nothing about them but counts goes to the log.
@MainActor
@Observable
final class WishlistBook {
    let album: PhotoAlbum
    /// In the order of the screen: the wishlist newest first, the food by day (`FoodDay`).
    private(set) var photos: [WishlistPhoto]
    /// Photos picked and still being prepared.
    private(set) var adding = 0
    /// Picked photos that could not be added since the last time this was cleared.
    var failedToAdd = 0

    @ObservationIgnored let store: WishlistStore
    @ObservationIgnored private let saver: JSONSaver<WishlistFile>
    @ObservationIgnored private let thumbnails = NSCache<NSUUID, UIImage>()
    /// Listed photos whose file is not here yet (on its way from iCloud): shown once it is.
    @ObservationIgnored private var waiting: [WishlistPhoto] = []
    /// Deleted photos (for iCloud: they go on the other devices too).
    @ObservationIgnored private var tombstones: [Tombstone] = []

    nonisolated static func folder(of album: PhotoAlbum) -> URL {
        URL.applicationSupportDirectory.appending(path: album.folder, directoryHint: .isDirectory)
    }

    nonisolated static func thumbnailFolder(of album: PhotoAlbum) -> URL {
        URL.cachesDirectory.appending(path: "\(album.folder)Thumbnails", directoryHint: .isDirectory)
    }

    init(_ album: PhotoAlbum = .wishlist, listsFolder: URL = ListsFolder.url, folder: URL? = nil, thumbnailFolder: URL? = nil) {
        self.album = album
        store = WishlistStore(
            folder: folder ?? Self.folder(of: album), thumbnailFolder: thumbnailFolder ?? Self.thumbnailFolder(of: album)
        )
        saver = JSONSaver(folder: listsFolder, fileName: album.listName)
        let file = saver.read()
        let checked = store.reconcile(file?.photos ?? [])
        photos = Self.ordered(checked.photos, in: album)
        waiting = checked.waiting
        tombstones = file?.tombstones ?? []
        if checked.missing > 0 {
            AppLog.warning("\(album.folder): \(checked.missing) listed photos have no file here (yet); not shown")
        }
        if checked.adopted > 0 {
            AppLog.warning("\(album.folder): \(checked.adopted) photo files were not in the list; kept")
        }
        if checked.missing > 0 || checked.adopted > 0 {
            persist()
        }
        AppLog.info("\(album.folder) photos: \(photos.count)")
    }

    private static func ordered(_ photos: [WishlistPhoto], in album: PhotoAlbum) -> [WishlistPhoto] {
        switch album {
        case .wishlist: WishlistPhoto.newestFirst(photos)
        case .food: FoodDay.days(of: photos, calendar: calendar).flatMap(\.photos)
        }
    }

    private static var calendar: Calendar { PlannerLocale.calendar(locale: AppLocale.current) }

    /// The food's photos by day, the newest day first.
    var days: [FoodDay] { FoodDay.days(of: photos, calendar: Self.calendar) }

    func photo(_ id: UUID) -> WishlistPhoto? {
        photos.first { $0.id == id }
    }

    private var file: WishlistFile {
        WishlistFile(photos: WishlistPhoto.newestFirst(photos + waiting), deleted: tombstones)
    }

    /// The wishlist of another device (or a backup) merged in. Returns the file's bytes.
    func receive(_ data: Data) throws -> Data {
        let merged = WishlistFile.merged(file, try JSONFileStore<WishlistFile>.decode(data))
        apply(merged)
        return try saver.saveNow(merged)
    }

    /// A backup's wishlist: its photos missing here come back (their files come with it).
    func restore(_ data: Data) throws {
        apply(WishlistFile.restored(file, from: try JSONFileStore<WishlistFile>.decode(data)))
        persist()
    }

    /// A photo's file from another device (or a backup), saved unless it is here already.
    /// Returns the file's bytes.
    func receivePhoto(_ data: Data, id: UUID) throws -> Data {
        let photo = WishlistPhoto(id: id, width: 0, height: 0)
        try store.saveCopy(data, of: photo)
        if let index = waiting.firstIndex(where: { $0.id == id }) {
            let arrived = waiting.remove(at: index)
            photos = Self.ordered(photos + [arrived], in: album)
        }
        return try Data(contentsOf: store.url(of: photo))
    }

    /// Deletes this device's copy of a photo deleted on another device.
    func removeLocalPhoto(_ id: UUID) {
        let photo = WishlistPhoto(id: id, width: 0, height: 0)
        thumbnails.removeObject(forKey: id as NSUUID)
        do {
            try store.delete(photo)
        } catch {
            AppLog.error("\(album.folder): could not delete a photo's file", error)
        }
    }

    /// Photos deleted here or on another device, whose files must go.
    var deletedPhotoIDs: Set<UUID> {
        Set(tombstones.map(\.id)).subtracting((photos + waiting).map(\.id))
    }

    private func apply(_ merged: WishlistFile) {
        let here = Self.ordered(merged.photos.filter { store.hasFile($0) }, in: album)
        let gone = Set(photos.map(\.id)).subtracting(here.map(\.id))
        for id in gone {
            thumbnails.removeObject(forKey: id as NSUUID)
        }
        if here != photos {
            photos = here
        }
        waiting = merged.photos.filter { !store.hasFile($0) }
        tombstones = merged.tombstones
    }

    func url(of photo: WishlistPhoto) -> URL {
        store.url(of: photo)
    }

    /// Adds photos picked in the system's photo picker, one after another, each in its place
    /// as soon as it is ready: at the top of the wishlist, or on the day it was taken (food;
    /// a picture that does not say when goes to today). The picker hands over the original
    /// files; the app never reads the photo library itself.
    func add(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        adding += items.count
        var added = 0
        for item in items {
            defer { adding -= 1 }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw WishlistImageError.notAnImage
                }
                let store = store
                let album = album
                let calendar = Self.calendar
                let now = AppClock.now
                let photo = try await Task.detached(priority: .userInitiated) {
                    try Self.added(data, to: store, album: album, now: now, calendar: calendar)
                }.value
                photos = Self.ordered(photos + [photo], in: album)
                persist()
                LocalChanges.post(SyncPath(photo: photo.id, in: album).path)
                added += 1
            } catch {
                failedToAdd += 1
                AppLog.error("\(album.folder): could not add a photo", error)
            }
        }
        AppLog.info("\(album.folder): \(added) photos added (\(photos.count) in all)")
    }

    /// The app's copy of a picked photo. Food remembers when it was taken, and that day.
    nonisolated static func added(
        _ data: Data, to store: WishlistStore, album: PhotoAlbum, now: Date, calendar: Calendar
    ) throws -> WishlistPhoto {
        switch album {
        case .wishlist:
            return try store.add(data)
        case .food:
            let taken = WishlistImages.taken(data, calendar: calendar, now: now) ?? now
            var photo = try store.add(data, created: taken)
            photo.day = PlannerDate(date: taken, calendar: calendar)
            photo.modified = now
            return photo
        }
    }

    /// Deletes the app's copy (never anything in the photo library).
    func delete(_ id: UUID) {
        guard let photo = photo(id) else { return }
        photos.removeAll { $0.id == id }
        tombstones = Tombstone.recording(deletionsFrom: [id], to: [], in: tombstones)
        thumbnails.removeObject(forKey: id as NSUUID)
        persist()
        let store = store
        Task.detached(priority: .utility) {
            do {
                try store.delete(photo)
            } catch {
                AppLog.error("Could not delete a photo's file", error)
            }
        }
        AppLog.info("\(album.folder) photo deleted (\(photos.count) left)")
    }

    /// The grid's small picture: from memory, else from the cache folder (made if missing).
    func thumbnail(of photo: WishlistPhoto) async -> UIImage? {
        if let cached = thumbnails.object(forKey: photo.id as NSUUID) {
            return cached
        }
        let store = store
        let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let data = try? store.thumbnail(of: photo) else { return nil }
            return UIImage(data: data)?.preparingForDisplay()
        }.value
        if let image {
            thumbnails.setObject(image, forKey: photo.id as NSUUID)
        } else {
            AppLog.warning("\(album.folder): could not make a thumbnail")
        }
        return image
    }

    /// The whole photo, ready to draw.
    func image(of photo: WishlistPhoto) async -> UIImage? {
        let url = store.url(of: photo)
        return await Task.detached(priority: .userInitiated) {
            UIImage(contentsOfFile: url.path(percentEncoded: false))?.preparingForDisplay()
        }.value
    }

    func waitUntilSaved() {
        saver.waitUntilSaved()
    }

    private func persist() {
        saver.save(file)
    }

    #if DEBUG
    /// `-DCSampleWishlist YES`, `-DCSampleFood YES`: five made-up photos (drawn by the code,
    /// not real ones), if there are none. They go through the same preparing as picked
    /// photos. The food: two today, two yesterday and one a week ago.
    func addSamplesIfRequested() {
        guard album == .food ? LaunchOptions.sampleFood : LaunchOptions.sampleWishlist, photos.isEmpty else { return }
        let start = Date(timeIntervalSince1970: 1_850_000_000)
        let today = PlannerDate(date: AppClock.now, calendar: Self.calendar)
        for index in 0..<5 {
            do {
                var photo = try store.add(Self.samplePhoto(index))
                switch album {
                case .wishlist:
                    photo.created = start.addingTimeInterval(TimeInterval(index * 60))
                case .food:
                    let day = today.adding(days: [0, 0, -1, -1, -7][index])
                    photo.day = day
                    photo.created = day.midnight(in: Self.calendar).addingTimeInterval(TimeInterval((1 + index) * 3600))
                }
                photos.append(photo)
            } catch {
                AppLog.error("Could not make a sample photo", error)
            }
        }
        photos = Self.ordered(photos, in: album)
        persist()
        AppLog.info("\(album.folder): sample photos added")
    }

    /// A colourful picture: a background, a big shape and a number. Some are portrait, some
    /// landscape, some square, like real photos.
    private static func samplePhoto(_ index: Int) -> Data {
        let sizes = [CGSize(width: 1600, height: 1200), CGSize(width: 1200, height: 1600), CGSize(width: 1400, height: 1400),
                     CGSize(width: 3000, height: 2000), CGSize(width: 1000, height: 1500)]
        let colors: [(UIColor, UIColor)] = [
            (UIColor(red: 0.98, green: 0.80, blue: 0.82, alpha: 1), UIColor(red: 0.85, green: 0.20, blue: 0.40, alpha: 1)),
            (UIColor(red: 0.80, green: 0.90, blue: 0.98, alpha: 1), UIColor(red: 0.15, green: 0.40, blue: 0.80, alpha: 1)),
            (UIColor(red: 0.86, green: 0.95, blue: 0.84, alpha: 1), UIColor(red: 0.20, green: 0.60, blue: 0.30, alpha: 1)),
            (UIColor(red: 0.99, green: 0.93, blue: 0.78, alpha: 1), UIColor(red: 0.90, green: 0.55, blue: 0.10, alpha: 1)),
            (UIColor(red: 0.90, green: 0.85, blue: 0.97, alpha: 1), UIColor(red: 0.50, green: 0.30, blue: 0.75, alpha: 1)),
        ]
        let size = sizes[index % sizes.count]
        let (background, shape) = colors[index % colors.count]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            background.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            shape.setFill()
            let side = min(size.width, size.height) * 0.55
            let rect = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
            switch index % 3 {
            case 0: UIBezierPath(ovalIn: rect).fill()
            case 1: UIBezierPath(roundedRect: rect, cornerRadius: side * 0.12).fill()
            default:
                let path = UIBezierPath()
                path.move(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.close()
                path.fill()
            }
            let number = NSAttributedString(string: "\(index + 1)", attributes: [
                .font: UIFont.systemFont(ofSize: side * 0.4, weight: .bold),
                .foregroundColor: UIColor.white,
            ])
            let textSize = number.size()
            number.draw(at: CGPoint(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2 + side * 0.08))
        }
        return image.jpegData(compressionQuality: 0.9) ?? Data()
    }
    #endif
}
