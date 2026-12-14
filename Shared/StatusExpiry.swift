import Foundation

// A status nobody has confirmed for too long is no longer a status (FR14a).
// The glanceable surfaces show no time (FR14) and fall back to the cache when
// a refresh fails — without this rule a complication would keep saying "OK"
// for hours while nothing reaches the network, the false all-clear D3 rules
// out. Past the limit a known status reads as unknown; the vocabulary, the
// symbols and the sentences for that already exist.
//
// The clock is `lastChecked` — the last *successful* poll (StatusMerge sets
// it; a failed refresh keeps the old value) — not `lastUpdated`, which is the
// source's own freshness and has its own warning (FR9).
//
// Pure Foundation, unit-tested; the timeline providers apply it per entry.
// The nearby widget applies the same limit to its last status request
// (NearbyWidgetContent, FR19c). The app's own lists don't: they show
// "Geprüft vor …" instead (FR9), and the live status marks itself as possibly
// outdated (FR21b).
nonisolated enum StatusExpiry {
    static func isExpired(_ elevator: MonitoredElevator, asOf date: Date) -> Bool {
        // Unknown has nothing left to expire. A status without a check time
        // carries no evidence of its age either way and stays as it is.
        guard elevator.isWorking != nil, let checked = elevator.lastChecked else { return false }
        return isExpired(checkedAt: checked, asOf: date)
    }

    // The rule itself, for a check time of any surface.
    static func isExpired(checkedAt checked: Date, asOf date: Date) -> Bool {
        date >= expiry(ofCheckAt: checked)
    }

    // When a status checked at `checked` stops being presentable.
    static func expiry(ofCheckAt checked: Date) -> Date {
        checked.addingTimeInterval(RefreshInterval.statusExpirySeconds)
    }

    // The elevators as a surface may present them at `date`: expired ones
    // lose their status and everything that only describes it — a reason or
    // a "seit …" on an unknown status would be as stale as the status. Check
    // and source times stay, they are what the expiry is measured against.
    static func apply(_ elevators: [MonitoredElevator], asOf date: Date) -> [MonitoredElevator] {
        elevators.map { elevator in
            guard isExpired(elevator, asOf: date) else { return elevator }
            var expired = elevator
            expired.isWorking = nil
            expired.statusSince = nil
            expired.stateExplanation = nil
            return expired
        }
    }

    // The moments after `date` at which a status will expire, ascending and
    // deduplicated — favorites are polled together, so this is usually one.
    // A timeline schedules an entry for each, so the surface flips on its
    // own even when no further refresh ever runs.
    static func upcomingExpiries(_ elevators: [MonitoredElevator], after date: Date) -> [Date] {
        let dates = elevators.compactMap { elevator -> Date? in
            guard elevator.isWorking != nil, let checked = elevator.lastChecked else { return nil }
            let expires = expiry(ofCheckAt: checked)
            return expires > date ? expires : nil
        }
        return Array(Set(dates)).sorted()
    }

    // Every date a timeline needs an entry for: now, then each expiry.
    static func timelineDates(_ elevators: [MonitoredElevator], from date: Date) -> [Date] {
        [date] + upcomingExpiries(elevators, after: date)
    }
}
