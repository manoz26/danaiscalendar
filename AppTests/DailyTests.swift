import Foundation
import PlannerCore
import Testing
import UIKit
import UserNotifications
@testable import DanaisCalendar

/// What goes to the system for each reminder, and the food's photos on the device.
@Suite("Reminders and food")
@MainActor
struct DailyTests {
    private func message(_ kind: ReminderKind, _ when: PlannedReminder.When) -> ReminderMessage {
        ReminderMessage(id: "x-\(kind.rawValue)", kind: kind, when: when, title: "Title", body: "Body")
    }

    @Test func aDailyReminderRepeats() throws {
        let request = SystemReminderCenter.request(for: message(.water, .daily(DayTime(13, 5))))
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.repeats)
        #expect(trigger.dateComponents.hour == 13)
        #expect(trigger.dateComponents.minute == 5)
        #expect(trigger.dateComponents.day == nil)
        #expect(trigger.nextTriggerDate() != nil)
        #expect(request.identifier == "x-water")
        #expect(request.content.title == "Title")
        #expect(request.content.sound != nil)
        // The category with the button "I drank".
        #expect(request.content.categoryIdentifier == ReminderResponder.waterCategory.identifier)
        #expect(ReminderResponder.waterCategory.actions.map(\.identifier) == [ReminderResponder.drank])
        #expect(ReminderResponder.waterCategory.actions.allSatisfy { !$0.options.contains(.foreground) }, "It does not open the app")
    }

    @Test func aSingleReminderComesAtItsMoment() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let tomorrow = PlannerDate(date: Date(), calendar: calendar).adding(days: 1)
        let request = SystemReminderCenter.request(for: message(.sleep, .once(tomorrow, DayTime(2, 45))))
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(!trigger.repeats)
        let next = try #require(trigger.nextTriggerDate())
        #expect(PlannerDate(date: next, calendar: calendar) == tomorrow)
        #expect(calendar.component(.hour, from: next) == 2)
        #expect(calendar.component(.minute, from: next) == 45)
        #expect(request.content.sound == nil, "Bedtime is quiet")
    }

    private func jpeg(_ color: UIColor) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 300, height: 200)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }.jpegData(compressionQuality: 0.9) ?? Data()
    }

    @Test func foodIsKeptByDayAndMergedWithTheOtherDevice() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "food-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let lists = root.appending(path: "Lists")
        let store = WishlistStore(folder: root.appending(path: "Food"), thumbnailFolder: root.appending(path: "Thumbnails"))
        let calendar = PlannerLocale.calendar(locale: AppLocale.current)
        let today = PlannerDate(year: 2026, month: 12, day: 13)
        let noon = today.midnight(in: calendar).addingTimeInterval(12 * 3600)

        // Without a note of the camera: today. The list on disk has both days.
        let lunch = try WishlistBook.added(jpeg(.brown), to: store, album: .food, now: noon, calendar: calendar)
        #expect(lunch.day == today)
        #expect(lunch.created == noon)
        var breakfast = try store.add(jpeg(.orange), created: noon.addingTimeInterval(-3 * 3600))
        breakfast.day = today
        var old = try store.add(jpeg(.green), created: noon.addingTimeInterval(-50 * 3600))
        old.day = today.adding(days: -2)
        try JSONFileStore<WishlistFile>(folder: lists, fileName: PhotoAlbum.food.listName)
            .save(WishlistFile(photos: [lunch, breakfast, old]))

        let book = WishlistBook(.food, listsFolder: lists, folder: store.folder, thumbnailFolder: root.appending(path: "Thumbnails"))
        #expect(book.days.map(\.date) == [today, today.adding(days: -2)])
        #expect(book.photos.map(\.id) == [breakfast.id, lunch.id, old.id], "In the order of the screen")

        // The other device added one yesterday: its list first, then its file.
        let added = WishlistPhoto(created: noon.addingTimeInterval(-24 * 3600), width: 300, height: 200, day: today.adding(days: -1))
        _ = try book.receive(JSONFileStore<WishlistFile>.encode(WishlistFile(photos: [added])))
        #expect(book.photos.count == 3)
        _ = try book.receivePhoto(jpeg(.blue), id: added.id)
        #expect(book.days.map(\.date) == [today, today.adding(days: -1), today.adding(days: -2)])

        book.delete(lunch.id)
        book.waitUntilSaved()
        #expect(book.deletedPhotoIDs == [lunch.id])
        let saved = try #require(try JSONFileStore<WishlistFile>(folder: lists, fileName: "food.json").load())
        #expect(Set(saved.photos.map(\.id)) == [breakfast.id, added.id, old.id])
        #expect(saved.photos.first { $0.id == added.id }?.day == today.adding(days: -1))
    }

    @Test func theDaysOfTheFoodAreNamed() {
        let today = PlannerDate(year: 2026, month: 12, day: 13)
        let greek = Locale(identifier: "el_GR"), english = Locale(identifier: "en_US")
        #expect(FoodDayTitle.text(for: PlannerDate(year: 2026, month: 12, day: 11), today: today, locale: greek) == "Παρασκευή 11 Δεκεμβρίου")
        #expect(FoodDayTitle.text(for: PlannerDate(year: 2026, month: 12, day: 11), today: today, locale: english) == "Friday, December 11")
        #expect(FoodDayTitle.text(for: PlannerDate(year: 2025, month: 12, day: 11), today: today, locale: greek).contains("2025"))
    }
}
