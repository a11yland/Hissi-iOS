import Foundation
import Testing
@testable import HissiCore

// FR19c: the nearby widget shows the nearest stations whatever their status,
// and turns every status unknown two hours after the last successful request.
@Suite struct NearbyWidgetContentTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let limit = RefreshInterval.statusExpirySeconds

    private func station(_ name: String, _ meters: Double, _ statuses: [Bool?]) -> NearbyStations.Station {
        NearbyStations.Station(
            name: name,
            distanceMeters: meters,
            elevators: statuses.enumerated().map { index, working in
                NearbyStations.Station.Elevator(id: "\(name)-\(index)", isWorking: working)
            }
        )
    }

    // Nearest first, as NearbyStations sorts them; mixed statuses with the
    // working ones nearest — the case the old filter hid.
    private var stations: [NearbyStations.Station] {
        [
            station("A", 100, [true, true]),
            station("B", 200, [true]),
            station("C", 300, [false, true]),
            station("D", 400, [nil]),
            station("E", 500, [true]),
            station("F", 600, [true]),
            station("G", 700, [true]),
            station("H", 800, [true]),
        ]
    }

    // MARK: - Selection

    @Test func rowsPerSize() {
        #expect(NearbyWidgetContent.rowCount(for: .small) == 1)
        #expect(NearbyWidgetContent.rowCount(for: .medium) == 3)
        #expect(NearbyWidgetContent.rowCount(for: .large) == 8)
        // The provider loads enough for the largest family.
        #expect(NearbyWidgetContent.stationLimit == 8)
    }

    // A station whose lifts all work is shown like any other, in distance
    // order — never skipped for a broken one further away.
    @Test func showsTheNearestStationsWhateverTheirStatus() {
        #expect(NearbyWidgetContent.shown(stations, for: .small).map(\.name) == ["A"])
        #expect(NearbyWidgetContent.shown(stations, for: .small).first?.status == .working)
        #expect(NearbyWidgetContent.shown(stations, for: .medium).map(\.name) == ["A", "B", "C"])
        #expect(NearbyWidgetContent.shown(stations, for: .large) == stations)
    }

    @Test func fewerStationsThanRowsShowsThemAll() {
        let two = Array(stations.prefix(2))
        #expect(NearbyWidgetContent.shown(two, for: .large) == two)
        #expect(NearbyWidgetContent.shown([], for: .small).isEmpty)
    }

    // MARK: - Expiry

    @Test func freshRequestKeepsTheStatuses() {
        let checked = now.addingTimeInterval(-(limit - 1))
        #expect(!NearbyWidgetContent.isExpired(checkedAt: checked, asOf: now))
        #expect(NearbyWidgetContent.presented(stations, checkedAt: checked, asOf: now) == stations)
    }

    // An old "in Betrieb" is the case the rule exists for — and an old
    // disruption is just as unconfirmed. Names, distances and order stay.
    @Test func requestOlderThanTheLimitTurnsEveryStationUnknown() {
        let checked = now.addingTimeInterval(-limit)
        #expect(NearbyWidgetContent.isExpired(checkedAt: checked, asOf: now))
        let presented = NearbyWidgetContent.presented(stations, checkedAt: checked, asOf: now)
        #expect(presented.allSatisfy { $0.status == .unknown })
        #expect(presented == NearbyStations.unconfirmed(stations))
        #expect(presented.map(\.name) == stations.map(\.name))
        #expect(presented.map(\.distanceMeters) == stations.map(\.distanceMeters))
    }

    // Same limit as the favorites widgets (FR14a): four refresh intervals.
    @Test func limitIsTheStatusExpiry() {
        #expect(limit == 2 * 60 * 60)
        let checked = now.addingTimeInterval(-limit)
        #expect(
            NearbyWidgetContent.isExpired(checkedAt: checked, asOf: now)
                == StatusExpiry.isExpired(checkedAt: checked, asOf: now)
        )
    }

    // No request ever answered for these statuses: nothing vouches for them.
    @Test func withoutARequestTheStatusesAreUnknown() {
        #expect(NearbyWidgetContent.isExpired(checkedAt: nil, asOf: now))
        #expect(
            NearbyWidgetContent.presented(stations, checkedAt: nil, asOf: now)
                .allSatisfy { $0.status == .unknown }
        )
        #expect(NearbyWidgetContent.timelineDates(checkedAt: nil, from: now) == [now])
    }

    // A check time ahead of the clock (clock change) is not old.
    @Test func checkInTheFutureIsNotExpired() {
        #expect(!NearbyWidgetContent.isExpired(checkedAt: now.addingTimeInterval(600), asOf: now))
    }

    // MARK: - Timeline

    // The second entry is the one that flips: as fetched now, unknown then.
    @Test func timelineFlipsToUnknownAtTheExpiry() {
        let dates = NearbyWidgetContent.timelineDates(checkedAt: now, from: now)
        #expect(dates == [now, now.addingTimeInterval(limit)])
        let entries = dates.map { NearbyWidgetContent.presented(stations, checkedAt: now, asOf: $0) }
        #expect(entries[0] == stations)
        #expect(entries[1].allSatisfy { $0.status == .unknown })
    }

    // An older request (the snapshot's age) expires sooner; an expired one
    // schedules nothing more.
    @Test func timelineCountsFromTheRequest() {
        let checked = now.addingTimeInterval(-1800)
        #expect(
            NearbyWidgetContent.timelineDates(checkedAt: checked, from: now)
                == [now, now.addingTimeInterval(limit - 1800)]
        )
        let expired = now.addingTimeInterval(-(limit + 60))
        #expect(NearbyWidgetContent.timelineDates(checkedAt: expired, from: now) == [now])
    }
}
