import Foundation

// Persistence side of ReviewGate (iOS app only — the store dialog exists only
// in the app target). Standard defaults like OnboardingState: local counters,
// nothing is sent anywhere.
@MainActor
enum ReviewState {
    private static let startsKey = "reviewStarts"
    private static let firstStartKey = "reviewFirstStart"
    private static let lastRequestKey = "reviewLastRequest"
    private static let versionAskedKey = "reviewVersionAsked"
    #if DEBUG
    // `-HissiReviewNow YES`: the thresholds pass at once, so the dialog can be
    // checked in the simulator. The calm-moment conditions still apply.
    private static let debugArgument = "HissiReviewNow"
    #endif

    // Once per cold start (HissiApp.init). Screenshot runs don't count.
    static func recordStart(now: Date = .now) {
        guard !DemoMode.isActive else { return }
        let defaults = UserDefaults.standard
        defaults.set(defaults.integer(forKey: startsKey) + 1, forKey: startsKey)
        if defaults.object(forKey: firstStartKey) == nil {
            defaults.set(now, forKey: firstStartKey)
        }
    }

    static func mayAsk(favorites: Int, moment: ReviewGate.Moment, now: Date = .now) -> Bool {
        // Screenshot runs must not show a system dialog.
        guard !DemoMode.isActive else { return false }
        let defaults = UserDefaults.standard
        return ReviewGate.mayAsk(
            starts: defaults.integer(forKey: startsKey),
            firstStart: defaults.object(forKey: firstStartKey) as? Date,
            favorites: favorites,
            lastRequest: defaults.object(forKey: lastRequestKey) as? Date,
            versionAsked: defaults.string(forKey: versionAskedKey),
            currentVersion: OnboardingState.currentVersion,
            now: now,
            isCalm: ReviewGate.isCalm(moment),
            thresholds: thresholds
        )
    }

    // The dialog was requested in this version; the store may or may not have
    // shown it, so the quota is spent either way.
    static func markAsked(now: Date = .now) {
        UserDefaults.standard.set(now, forKey: lastRequestKey)
        UserDefaults.standard.set(OnboardingState.currentVersion, forKey: versionAskedKey)
    }

    private static var thresholds: ReviewGate.Thresholds {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: debugArgument) {
            return ReviewGate.Thresholds(minStarts: 0, minDaysSinceFirstStart: 0, minFavorites: 0, minDaysSinceLastRequest: 0)
        }
        #endif
        return ReviewGate.Thresholds()
    }
}
