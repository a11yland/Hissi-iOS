import Foundation

// Two writers feed the watch's mirror: the phone's push (which elevators, in
// which order, and the status the phone knew when it sent them) and the
// watch's own status requests. WatchConnectivity replays the last push on
// every activation, however old it is, and a push can land while a request is
// in flight — so neither may simply replace the other: a replayed push would
// hide a disruption the watch already knows about (or bring back one that is
// over), and a finished request would bring back a favorite that was just removed.
//
// The rule: the list decides membership and order, the newer successful check
// (`lastChecked`) decides the status.
//
// Pure Foundation, unit-tested.
nonisolated enum ElevatorMirror {
    // `records` is keyed by the id the list uses: a refresh can answer a
    // seed-id favorite with its live record, under a different id (StatusMerge).
    static func adopting(
        _ records: [String: MonitoredElevator],
        into list: [MonitoredElevator]
    ) -> [MonitoredElevator] {
        list.map { elevator in
            guard var newer = records[elevator.id],
                  let checked = newer.lastChecked,
                  checked > elevator.lastChecked ?? .distantPast
            else { return elevator }
            // Placement belongs to the list, like in the app's own cache merge.
            newer.elevatorIndex = elevator.elevatorIndex
            newer.addedAt = elevator.addedAt
            return newer
        }
    }

    // Another copy of the list, e.g. the stored mirror against a push.
    static func adopting(
        _ others: [MonitoredElevator],
        into list: [MonitoredElevator]
    ) -> [MonitoredElevator] {
        adopting(Dictionary(others.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }), into: list)
    }

    // The outcome of ElevatorRefresher.refreshAll(requested), which answers in
    // the order it was asked. `list` is the mirror as it stands now, not as it
    // was when the request went out.
    static func adopting(
        refreshed: [MonitoredElevator],
        of requested: [MonitoredElevator],
        into list: [MonitoredElevator]
    ) -> [MonitoredElevator] {
        let records = Dictionary(
            zip(requested, refreshed).map { ($0.id, $1) },
            uniquingKeysWith: { first, _ in first }
        )
        return adopting(records, into: list)
    }
}
