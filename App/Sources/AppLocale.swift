import Foundation
import PlannerCore

// Shared with the widget (project.yml): keep it free of the app's other types.

enum AppLocale {
    /// Locale for printed dates and names: the language iOS chose for the app,
    /// with the device region.
    static var current: Locale {
        PlannerLocale.resolve(
            preferredLocalization: Bundle.main.preferredLocalizations.first,
            region: Locale.current.region?.identifier
        )
    }
}

extension EventClock {
    /// The device's clock (12 or 24 hours, as set in the iPad's settings) in the app's language.
    static var current: EventClock {
        let cycle = Locale.current.hourCycle
        return EventClock(
            calendar: PlannerLocale.calendar(locale: AppLocale.current),
            uses24Hour: cycle == .zeroToTwentyThree || cycle == .oneToTwentyFour
        )
    }
}
