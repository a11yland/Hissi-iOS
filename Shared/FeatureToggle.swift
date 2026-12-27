import Foundation

// Feature toggles for work that lands on main before it is released
// (trunk-based development). The app decides at launch (DEBUG: a launch
// argument; TestFlight builds: on) and mirrors the decision into the App
// Group, so code in Shared/ and the extensions follow.
nonisolated enum FeatureToggle {
    // `-HissiStandingAlerts YES` (DEBUG): standing disruption alerts, the
    // sheet with two cards behind the bell and its notices
    // (a11yland/Hissi#40, FR21a, FR28, FR29).
    static let standingAlertsArgument = "HissiStandingAlerts"
    private static let standingAlertsKey = "featureStandingAlerts"

    private static var group: UserDefaults? {
        UserDefaults(suiteName: ElevatorCache.appGroupID)
    }

    static var standingAlerts: Bool {
        group?.bool(forKey: standingAlertsKey) == true
    }

    // App launch only.
    static func adopt(standingAlerts: Bool) {
        group?.set(standingAlerts, forKey: standingAlertsKey)
    }
}
