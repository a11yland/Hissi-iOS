import Foundation

// What the "In der Nähe" widget shows (FR19c), as far as it is decidable
// without WidgetKit: which stations make the tile, and whether their statuses
// may still be presented. Pure Foundation, unit-tested; NearbyWidget maps the
// widget family onto `Size` and builds its timeline from `timelineDates`.
nonisolated enum NearbyWidgetContent {
    enum Size: CaseIterable {
        case small, medium, large
    }

    // The nearest station when small, three when medium, eight when large —
    // what each family has room for, like the Android widget (one, three when
    // wide, eight when tall).
    static func rowCount(for size: Size) -> Int {
        switch size {
        case .small:  1
        case .medium: 3
        case .large:  8
        }
    }

    // What the provider loads (and asks the status for): enough for the
    // largest family, so every family renders from the same entry.
    static let stationLimit = Size.allCases.map(rowCount(for:)).max() ?? 1

    // Every station, whatever its status — a nearby station whose lifts all
    // run is the answer to "where can I go?", not noise to filter out. The
    // order stays the distance order NearbyStations gave: status is what a
    // row says, not where it sits.
    static func shown(_ stations: [NearbyStations.Station], for size: Size) -> [NearbyStations.Station] {
        Array(stations.prefix(rowCount(for: size)))
    }

    // MARK: - Expiry (FR19c, D3)

    // The widget shows no time, so a status nobody confirmed for too long
    // must not keep looking current: past the same limit as the favorites
    // widgets (StatusExpiry, FR14a) every station reads as unknown. The clock
    // is the last successful status request for these rows (`checkedAt`) —
    // nearby rows carry no per-elevator check time, and all of them were
    // asked in the same request. Without one (nothing ever answered for
    // these statuses) there is nothing that vouches for them either.
    static func isExpired(checkedAt: Date?, asOf date: Date) -> Bool {
        guard let checkedAt else { return true }
        return StatusExpiry.isExpired(checkedAt: checkedAt, asOf: date)
    }

    // The stations as the widget may present them at `date`: as they are, or
    // with every status unknown once the request that set them is too old.
    static func presented(
        _ stations: [NearbyStations.Station],
        checkedAt: Date?,
        asOf date: Date
    ) -> [NearbyStations.Station] {
        isExpired(checkedAt: checkedAt, asOf: date) ? NearbyStations.unconfirmed(stations) : stations
    }

    // Every date the timeline needs an entry for: now, and the expiry if it
    // is still ahead — so the widget turns to unknown on its own when no
    // reload gets through.
    static func timelineDates(checkedAt: Date?, from date: Date) -> [Date] {
        guard let checkedAt else { return [date] }
        let expiry = StatusExpiry.expiry(ofCheckAt: checkedAt)
        return expiry > date ? [date, expiry] : [date]
    }
}
