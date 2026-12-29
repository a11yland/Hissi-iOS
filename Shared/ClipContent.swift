import Foundation

// What the App Clip (HissiClip/) shows, pure and unit-tested: the stations of
// the bundled seed catalog, the ones matching a query, and one station with
// the answer of its status request. The clip never builds the live catalog —
// that takes 30 to 60 seconds, and someone who scanned a code at a station
// needs the answer now. The seed names the station's elevators under their
// live ids, so one targeted request is enough. The price: an elevator added
// upstream after the release is missing until the next one.
nonisolated struct ClipStation: Identifiable, Hashable, Sendable {
    let name: String
    let region: TransitRegion
    // Seed records: names and networks, never a status.
    let records: [AccessibilityCloudClient.Equipment]

    var id: String { name }
    var elevatorIds: Set<String> { Set(records.map(\.id)) }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.name == rhs.name }
    func hash(into hasher: inout Hasher) { hasher.combine(name) }
}

nonisolated struct ClipRegion: Identifiable, Equatable, Sendable {
    let region: TransitRegion
    let stations: [ClipStation]
    var id: String { region.rawValue }
}

nonisolated enum ClipContent {
    // One entry per station name, the key the app's search groups by as well.
    // In the search's order: regions as declared, names alphabetical.
    static func stations(in catalog: [AccessibilityCloudClient.Equipment]) -> [ClipStation] {
        let byRegion = Dictionary(
            grouping: Dictionary(grouping: catalog.filter { !$0.stationName.isEmpty }, by: \.stationName)
                .map { name, records in
                    ClipStation(
                        name: name,
                        region: records.compactMap(\.region).first ?? TransitRegion.inferred(from: name),
                        records: records
                    )
                },
            by: \.region
        )
        return TransitRegion.allCases.flatMap { region in
            (byRegion[region] ?? []).sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        }
    }

    // The app's own matching ("Hbf" finds "Hauptbahnhof"), asked once per
    // station instead of once per elevator.
    static func matches(_ query: String, in stations: [ClipStation]) -> [ClipRegion] {
        let names = Set(
            AccessibilityCloudClient
                .matchStations(
                    query.trimmingCharacters(in: .whitespacesAndNewlines),
                    in: stations.compactMap(\.records.first)
                )
                .map(\.stationName)
        )
        let matching = Dictionary(grouping: stations.filter { names.contains($0.name) }, by: \.region)
        return TransitRegion.allCases.compactMap { region in
            matching[region].map { ClipRegion(region: region, stations: $0) }
        }
    }

    // The stations within walking distance, nearest first — the app's nearby
    // rule and limit. Every status is unknown: the seed carries none.
    static func nearest(
        toLatitude latitude: Double, longitude: Double, in stations: [ClipStation]
    ) -> [NearbyStations.Station] {
        NearbyStations.nearest(
            toLatitude: latitude, longitude: longitude, in: stations.flatMap(\.records)
        )
    }

    // The station as its latest request answered, and only that one: an
    // elevator the answer leaves out is unknown, and so is every elevator
    // after a failed request (an empty answer). A status from an earlier
    // request is never carried over.
    static func rollup(
        of station: ClipStation,
        answer: [String: AccessibilityCloudClient.Equipment]
    ) -> NearbyStations.Station {
        let unanswered = NearbyStations.Station(
            name: station.name,
            distanceMeters: 0,
            elevators: station.records.map { .init(id: $0.id, isWorking: nil) }
        )
        return NearbyStations.restated([unanswered], with: answer)[0]
    }

    // Its elevators by network, broken ones first within each.
    static func group(
        of station: ClipStation,
        answer: [String: AccessibilityCloudClient.Equipment]
    ) -> StationGroup {
        var group = SearchGrouping.station(
            rollup(of: station, answer: answer),
            records: Dictionary(station.records.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            fresh: answer
        )
        group.sections = group.sections.map { section in
            var section = section
            section.elevators = ElevatorRanking.byUrgency(section.elevators)
            return section
        }
        return group
    }
}
