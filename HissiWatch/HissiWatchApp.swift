import SwiftUI

@main
struct HissiWatchApp: App {
    init() {
        #if DEBUG
        // Screenshot runs: the favorites the phone would push, without
        // depending on a paired phone (WatchSync ignores pushes meanwhile).
        if DemoMode.seedsFavorites {
            ElevatorCache.save(DemoFixtures.favorites(from: DemoFixtures.catalog()))
        }
        #endif
        // Here, not in the view: when the system wakes the app in the
        // background for a push there may be no view yet, and without an
        // active session the push would not reach the complications.
        _ = WatchSync.shared
    }

    var body: some Scene {
        WindowGroup {
            WatchContentView()
        }
    }
}
