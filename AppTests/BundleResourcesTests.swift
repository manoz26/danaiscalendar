import CoreText
import Foundation
import Testing
import UIKit
@testable import DanaisCalendar

/// Runs inside the app, so `Bundle.main` is the real app bundle.
@Suite("App bundle resources")
@MainActor
struct BundleResourcesTests {
    @Test(arguments: ["Inter-Regular", "Inter-Medium", "Inter-SemiBold", "Inter-Bold"])
    func interIsRegistered(postScriptName: String) throws {
        let font = try #require(UIFont(name: postScriptName, size: 20), "\(postScriptName) is not registered")
        #expect(font.fontName == postScriptName)
    }

    @Test func interHasGreekGlyphs() throws {
        let font = try #require(UIFont(name: "Inter-Bold", size: 20))
        let text = "ΑΒΓΔΕΖΗΘΙΚΛΜΝΞΟΠΡΣΤΥΦΧΨΩΪΫαβγδεζηθικλμνξοπρσςτυφχψωάέήίόύώ"
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        let allFound = CTFontGetGlyphsForCharacters(font as CTFont, characters, &glyphs, characters.count)
        #expect(allFound)
        #expect(!glyphs.contains(0))
    }

    @Test func greekAndEnglishLocalizationsAreBundled() throws {
        #expect(Bundle.main.localizations.contains("en"))
        #expect(Bundle.main.localizations.contains("el"))

        let greekPath = try #require(Bundle.main.path(forResource: "el", ofType: "lproj"))
        let greek = try #require(Bundle(path: greekPath))
        #expect(greek.localizedString(forKey: "Month page for %@", value: nil, table: nil) == "Σελίδα μήνα: %@")
        #expect(greek.localizedString(forKey: "Diagnostics", value: nil, table: nil) == "Διαγνωστικά")
    }

    @Test(arguments: [
        ("Goals", "Στόχοι"),
        ("To do list", "Να κάνω"),
        ("Memo", "Σημειώσεις"),
        ("To buy", "Να αγοράσω"),
        ("Weekly", "Εβδομάδες"),
        ("Week", "Εβδομάδα"),
        ("Notes", "Σημειώσεις"),
        ("Week page for %@", "Σελίδα εβδομάδας: %@"),
        ("Today", "Σήμερα"),
        ("Year page for %@", "Σελίδα έτους: %@"),
        ("Pen", "Στυλό"),
        ("Highlighter", "Μαρκαδόρος"),
        ("Undo", "Αναίρεση"),
        ("Draw with finger too", "Σχέδιο και με δάχτυλο"),
        ("Notes for %@", "Σημειώσεις: %@"),
        ("Birthdays", "Γενέθλια"),
        ("%@'s birthday", "%@ — γενέθλια"),
        ("Wishlist", "Λίστα επιθυμιών"),
        ("Food", "Φαγητό"),
        ("Habits", "Συνήθειες"),
        ("No sauce", "Χωρίς σως"),
        ("Reminders", "Υπενθυμίσεις"),
        ("I drank", "Ήπια"),
        ("Time for water", "Ώρα για νερό"),
    ])
    func plannerTextsAreInGreek(key: String, greekText: String) throws {
        let greekPath = try #require(Bundle.main.path(forResource: "el", ofType: "lproj"))
        let greek = try #require(Bundle(path: greekPath))
        #expect(greek.localizedString(forKey: key, value: nil, table: nil) == greekText)
    }

    @Test func infoPlistBasics() {
        let info = Bundle.main.infoDictionary ?? [:]
        #expect(info["ITSAppUsesNonExemptEncryption"] as? Bool == false)
        #expect(info["CFBundleDisplayName"] as? String == "Danai's Calendar")
        #expect(info["UIUserInterfaceStyle"] as? String == "Light")
        // The wishlist uses the system's photo picker, which needs no access to the library.
        #expect(info["NSPhotoLibraryUsageDescription"] == nil)
        #expect(info["NSPhotoLibraryAddUsageDescription"] == nil)
        // The background refresh of the snack reminder.
        #expect(info["UIBackgroundModes"] as? [String] == ["fetch"])
        #expect(info["BGTaskSchedulerPermittedIdentifiers"] as? [String] == [ReminderBook.refreshTask])
    }

    @Test func buildInfoForDiagnostics() {
        let info = Bundle.main.infoDictionary ?? [:]
        #expect(info["DCGitCommit"] as? String == "dev")
        #expect(info["DCAppGroup"] as? String == "group.com.manoz26.danaiscalendar")
        #expect(info["DCICloudContainer"] as? String == "iCloud.com.manoz26.danaiscalendar")
    }

    @Test func privacyManifestIsBundled() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try #require(NSDictionary(contentsOf: url))
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        // The app uses UserDefaults (tools, settings): Apple rejects builds that don't say why.
        let apis = manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]] ?? []
        let userDefaults = apis.first { $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults" }
        #expect(userDefaults?["NSPrivacyAccessedAPITypeReasons"] as? [String] == ["CA92.1"])
    }
}
