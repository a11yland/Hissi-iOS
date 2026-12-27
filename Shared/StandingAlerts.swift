import Foundation

// Standing disruption alerts (a11yland/Hissi#40, FR21a): the app tells the
// user when a favorite breaks or is repaired, from background checks, without
// a push server. The rules are pure so they stay unit-testable in the SwiftPM
// package and shared with Hissi-Android (Fixtures/standing_alerts.json).
//
// The baseline is the state the app last announced, per elevator id. Only
// transitions against it alert; a standing disruption never repeats itself.
//
// nonisolated throughout: pure value types built from nonisolated contexts
// (background task) while the targets default actor isolation to MainActor.

// What the app announced last: the favorites it knew (`known`) and the ones it
// announced as out of service (`broken`).
nonisolated struct AlertBaseline: Codable, Equatable {
    var known: Set<String>
    var broken: Set<String>
}

// One notification per check. `others` counts the further elevators that
// changed the same way in that check.
nonisolated enum StandingAlert: Equatable {
    case broke(station: String, others: Int)
    case repaired(station: String, others: Int)

    var title: String {
        switch self {
        case .broke:    String(localized: "Aufzug außer Betrieb")
        case .repaired: String(localized: "Aufzug läuft wieder")
        }
    }

    var body: String {
        switch self {
        case .broke(let station, let others), .repaired(let station, let others):
            others > 0 ? String(localized: "\(station) und \(others) weitere") : station
        }
    }

    // Only a breakdown interrupts; a repair can wait for the next look.
    var isTimeSensitive: Bool {
        if case .broke = self { true } else { false }
    }
}

nonisolated enum StandingAlerts {
    // Decides on one check: whether it alerts and the baseline to keep. The
    // service break (ServiceBreak) is quiet and leaves the baseline untouched,
    // so a break seen at 04:30 is neither announced nor remembered.
    static func evaluate(
        baseline: AlertBaseline?,
        current: [MonitoredElevator],
        now: Date
    ) -> (alert: StandingAlert?, baseline: AlertBaseline?) {
        if ServiceBreak.contains(now) {
            return (nil, baseline)
        }

        let currentIds = Set(current.map(\.id))
        let brokenNow = Set(current.filter { $0.isWorking == false }.map(\.id))

        // First check: seed silently. Nothing was announced before, so nothing
        // a user has not been told about can count as news.
        guard let baseline else {
            return (nil, AlertBaseline(known: currentIds, broken: brokenNow))
        }

        // A favorite added since the last check is not news, and neither is
        // an unknown reading (source failure): both only enter or stay as they
        // were.
        let newlyBroken = current.filter {
            $0.isWorking == false && baseline.known.contains($0.id) && !baseline.broken.contains($0.id)
        }
        let repaired = current.filter {
            $0.isWorking == true && baseline.broken.contains($0.id)
        }

        // Bad news outranks good news; one alert per check.
        let alert: StandingAlert?
        if let first = newlyBroken.first {
            alert = .broke(station: first.stationName, others: newlyBroken.count - 1)
        } else if let first = repaired.first {
            alert = .repaired(station: first.stationName, others: repaired.count - 1)
        } else {
            alert = nil
        }

        // A repair that is not announced is still a repair: it leaves `broken`
        // here, so the same elevator is not announced later either.
        let repairedIds = Set(repaired.map(\.id))
        let stillBroken = baseline.broken
            .intersection(currentIds)
            .subtracting(repairedIds)
            .union(brokenNow)

        return (alert, AlertBaseline(known: currentIds, broken: stillBroken))
    }

    // The test log's entry for a posted alert. The disruption's start is the
    // provider's statusSince of the elevator the alert names: the first one
    // that broke since `baseline`, not one at that station that was out of
    // service before, whose earlier start would overstate the delay. Repairs
    // have no start. `baseline` is the one `evaluate` compared against.
    static func logEntry(
        for alert: StandingAlert,
        baseline: AlertBaseline?,
        current: [MonitoredElevator],
        postedAt: Date
    ) -> AlertLog.Entry {
        switch alert {
        case .broke(let station, _):
            let start = current.first {
                $0.isWorking == false
                    && baseline?.known.contains($0.id) == true
                    && baseline?.broken.contains($0.id) == false
            }?.statusSince
            return AlertLog.Entry(postedAt: postedAt, disruptionStart: start, kind: .broke, station: station)
        case .repaired(let station, _):
            return AlertLog.Entry(postedAt: postedAt, disruptionStart: nil, kind: .repaired, station: station)
        }
    }
}
