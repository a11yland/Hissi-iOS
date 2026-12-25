import Foundation

// nonisolated: plain constants read from nonisolated rules (LiveStatusRules,
// StatusExpiry) while the targets default actor isolation to MainActor.
nonisolated enum RefreshInterval {
    static let minutes: Int = 30
    static let seconds: TimeInterval = TimeInterval(minutes * 60)

    // While the live status (Live Activity) is running the app polls tighter:
    // the activity is the surface the user is actually looking at, and it lives
    // at most a couple of hours. Still one targeted request per refresh, so the
    // request budget stays bounded (Q4).
    static let liveStatusMinutes: Int = 10
    static let liveStatusSeconds: TimeInterval = TimeInterval(liveStatusMinutes * 60)

    static func interval(liveStatusRunning: Bool) -> TimeInterval {
        liveStatusRunning ? liveStatusSeconds : seconds
    }

    // How long a status stays presentable without a successful check before
    // the glanceable surfaces show it as unknown (FR14a, StatusExpiry). Four
    // cycles, not two like the live status: the system throttles widget and
    // complication reloads well beyond the cadence, and a tighter limit
    // would read "unknown" in normal operation.
    static let statusExpiryIntervals: Int = 4
    static let statusExpirySeconds: TimeInterval = seconds * TimeInterval(statusExpiryIntervals)

    // A timeline reload that lands right after something else wrote the cache
    // (the app's refresh, the watch sync) answers from it instead of fetching
    // again — several widget kinds reload at once, and each would otherwise
    // repeat the same request.
    static let cacheReuseSeconds: TimeInterval = 90
}
