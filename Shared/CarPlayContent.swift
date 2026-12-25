import Foundation

// What the CarPlay app shows: the saved stations, each with the verdict over
// its saved elevators, and per station the elevators behind that verdict.
// Pure and unit-tested; the CarPlay templates (Hissi/CarPlay) only draw it.
//
// Finished strings rather than records on purpose: two contents are equal
// exactly when the screen would look the same, so the templates are only
// touched when something visible changed.
//
// nonisolated: a pure value type, while the targets default to MainActor.
nonisolated struct CarPlayContent: Equatable {
    struct Line: Equatable {
        let title: String
        let detail: String
    }

    struct Station: Equatable, Identifiable {
        let name: String
        let status: ElevatorStatus
        let detail: String
        let lines: [Line]
        // Driving directions in Apple Maps. Nil without a coordinate: no
        // button rather than a route to a guessed place.
        let directionsURL: URL?

        var id: String { name }
    }

    let stations: [Station]
    // Above the list: how old the statuses are, or that the last refresh
    // failed. Nil without favorites.
    let header: String?

    // CPInformationTemplate shows ten items at most.
    static let maxLines = 10

    // `limit` is what the car allows (CPListTemplate.maximumItemCount).
    init(
        favorites: [MonitoredElevator],
        failure: RefreshFailureNotice? = nil,
        now: Date = Date(),
        limit: Int
    ) {
        // A driver acts on this at a glance, so a status nobody has confirmed
        // for two hours reads as unknown, as in the widgets (FR14a).
        let current = StatusExpiry.apply(favorites, asOf: now)

        // Grouped by station name, the key search and nearby use too. The
        // favorites' order decides the stations' order.
        var order: [String] = []
        var groups: [String: [MonitoredElevator]] = [:]
        for elevator in current {
            let name = elevator.stationName.isEmpty ? elevator.elevatorDescription : elevator.stationName
            if groups[name] == nil { order.append(name) }
            groups[name, default: []].append(elevator)
        }
        var all = order.map { Self.station(name: $0, elevators: groups[$0] ?? [], now: now) }

        // Only when the car cuts the list short does urgency override the
        // user's order: a broken elevator must not fall off the end.
        let hidden = max(0, all.count - max(0, limit))
        if hidden > 0 {
            all = all.enumerated()
                .sorted { (Self.rank($0.element.status), $0.offset) < (Self.rank($1.element.status), $1.offset) }
                .prefix(max(0, limit))
                .map(\.element)
        }
        stations = all

        var parts: [String] = []
        if let failure {
            parts.append(failure.title)
            parts.append(failure.detail(now: now))
        } else if let checked = favorites.compactMap(\.lastChecked).max() {
            parts.append(String(localized: "Geprüft \(MonitoredElevator.relativeTime(since: checked, now: now))"))
        }
        if hidden > 0 { parts.append(String(localized: "+ \(hidden) weitere")) }
        header = parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // Whether the CarPlay app should ask for new statuses. On the newest
    // check, not the oldest: an elevator that is gone upstream never gets a
    // new one and would otherwise keep the app polling. While nothing gets
    // through the newest check ages too, so every tick tries again.
    static func isRefreshDue(_ favorites: [MonitoredElevator], after age: TimeInterval, now: Date = Date()) -> Bool {
        guard !favorites.isEmpty else { return false }
        guard let checked = favorites.compactMap(\.lastChecked).max() else { return true }
        return now.timeIntervalSince(checked) >= age
    }

    private static func station(name: String, elevators: [MonitoredElevator], now: Date) -> Station {
        // The roll-up of the nearby rows, for the same words ("1 von 2 außer
        // Betrieb"); the distance plays no part here.
        let rollUp = NearbyStations.Station(
            name: name,
            distanceMeters: 0,
            elevators: elevators.map { .init(id: $0.id, isWorking: $0.isWorking) }
        )
        let detail = if elevators.count == 1, let only = elevators.first {
            statusLine(only, now: now)
        } else {
            rollUp.statusLabel
        }

        var lines = ElevatorRanking.byUrgency(elevators).map { elevator in
            Line(
                title: elevator.elevatorDescription.isEmpty
                    ? String(localized: "Aufzug")
                    : elevator.elevatorDescription,
                detail: statusLine(elevator, now: now)
            )
        }
        if lines.count > maxLines {
            let rest = lines.count - (maxLines - 1)
            lines = lines.prefix(maxLines - 1) + [Line(title: String(localized: "+ \(rest) weitere"), detail: "")]
        }

        return Station(
            name: name,
            status: rollUp.status,
            detail: detail,
            lines: lines,
            directionsURL: elevators.lazy.compactMap(directionsURL).first
        )
    }

    // "Außer Betrieb seit 3 Tagen", units written out.
    private static func statusLine(_ elevator: MonitoredElevator, now: Date) -> String {
        ElevatorStatus(isWorking: elevator.isWorking).sentence(since: elevator.shownStatusSince, now: now)
    }

    // The maps: scheme opens Maps on the car's screen when the CarPlay scene
    // opens it; dirflg=d asks for driving directions.
    private static func directionsURL(to elevator: MonitoredElevator) -> URL? {
        guard let latitude = elevator.latitude, let longitude = elevator.longitude else { return nil }
        // Double's description always uses a point, whatever the locale.
        return URL(string: "maps://?daddr=\(latitude),\(longitude)&dirflg=d")
    }

    private static func rank(_ status: ElevatorStatus) -> Int {
        switch status {
        case .broken:  0
        case .unknown: 1
        case .working: 2
        }
    }
}
