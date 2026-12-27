import Foundation

// Decides whether the app may ask for a store rating now (FR18a): the system
// dialog only after the app has helped — enough starts and days, at least one
// favorite — at a calm moment, and at most once per app version with a gap to
// the last request, because the store limits the dialog itself and does not
// tell us whether it appeared. Pure; the iOS app feeds it the persisted state
// (ReviewState) and what the screen shows (`Moment`), tests cover the matrix
// (review_gate.json is shared with Hissi-Android).
nonisolated enum ReviewGate {
    struct Thresholds: Equatable {
        var minStarts = 5
        var minDaysSinceFirstStart = 7
        var minFavorites = 1
        var minDaysSinceLastRequest = 120
    }

    // What the screen shows at the moment of asking. The app reads it from
    // its own state and passes the result in; `isCalm` says all of it holds.
    struct Moment: Equatable {
        // The favorites refresh that just landed reached every favorite.
        var refreshSucceeded: Bool
        // Every favorite is "in Betrieb" — none out of service, none unknown.
        var allFavoritesWorking: Bool
        var sceneActive: Bool
        // The favorites list itself: no query, search closed, not the nearby
        // screen, not reordering.
        var onFavorites: Bool
        // A welcome, "Was ist neu", live-status or "Über Hissi" sheet is open.
        var sheetOpen: Bool
        // The undo bar of a removed favorite is showing.
        var undoShowing: Bool
        // A detail is open on a compact width (it also covers the map).
        var detailOpen: Bool
    }

    static func isCalm(_ moment: Moment) -> Bool {
        moment.refreshSucceeded
            && moment.allFavoritesWorking
            && moment.sceneActive
            && moment.onFavorites
            && !moment.sheetOpen
            && !moment.undoShowing
            && !moment.detailOpen
    }

    static func mayAsk(
        starts: Int,
        firstStart: Date?,
        favorites: Int,
        lastRequest: Date?,
        versionAsked: String?,
        currentVersion: String,
        now: Date,
        isCalm: Bool,
        thresholds: Thresholds = Thresholds()
    ) -> Bool {
        guard isCalm,
              starts >= thresholds.minStarts,
              let firstStart,
              now.timeIntervalSince(firstStart) >= days(thresholds.minDaysSinceFirstStart),
              favorites >= thresholds.minFavorites,
              versionAsked != currentVersion
        else { return false }
        // Never asked (no request) or asked in an older version: the gap to
        // the last request applies in both cases.
        guard let lastRequest else { return true }
        return now.timeIntervalSince(lastRequest) >= days(thresholds.minDaysSinceLastRequest)
    }

    private static func days(_ count: Int) -> TimeInterval {
        TimeInterval(count) * 86_400
    }
}
