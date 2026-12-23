import Foundation
import WatchConnectivity
import WidgetKit

@MainActor
final class WatchSync: NSObject, ObservableObject {
    static let shared = WatchSync()
    static let payloadKey = "elevators"

    @Published private(set) var received: [MonitoredElevator]?

    private override init() {
        super.init()
        guard WCSession.isSupported(), !DemoMode.isActive else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
        // applicationContext is replayed on activation — surface any cached payload.
        decode(session.receivedApplicationContext)
    }

    private func decode(_ context: [String: Any]) {
        guard
            let data = context[Self.payloadKey] as? Data,
            let elevators = try? JSONDecoder().decode([MonitoredElevator].self, from: data)
        else { return }
        // The context is replayed on every activation, hours old if the phone
        // hasn't pushed since — it must not undo what the watch has checked
        // itself in the meantime.
        let stored = ElevatorCache.load()
        let merged = ElevatorMirror.adopting(stored, into: elevators)
        received = merged
        // A replay that changes nothing costs no reload (the budget is small).
        guard merged != stored || !ElevatorCache.hasStoredOnce else { return }
        // Persist into the watch's App Group so the complications (which can't
        // read the phone's favorites) have data, then refresh them.
        ElevatorCache.save(merged)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension WatchSync: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let context = session.receivedApplicationContext
        Task { @MainActor in self.decode(context) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.decode(applicationContext) }
    }
}
