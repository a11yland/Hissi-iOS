import Foundation
import Combine
import WidgetKit

@MainActor
class WatchElevatorService: ObservableObject {
    @Published var elevators: [MonitoredElevator] = []
    private var isRefreshing = false

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        // Favorites live on the phone and arrive via WatchConnectivity. The
        // self-fetch only has the watch's mirrored cache to work from.
        let requested = ElevatorCache.load()
        // The complication may have checked while the app was away: show what
        // it knows right away, so list and face agree before the request is back.
        elevators = requested
        let (refreshed, failed) = await ElevatorRefresher.refreshAll(requested)
        // Read again: a push may have changed the favorites meanwhile.
        let updated = ElevatorMirror.adopting(refreshed: refreshed, of: requested, into: ElevatorCache.load())
        elevators = updated
        // The complications read the same mirror. Without this they would
        // keep a disruption on the face that the app itself shows as over.
        guard failed.count < requested.count else { return }
        ElevatorCache.save(updated)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
