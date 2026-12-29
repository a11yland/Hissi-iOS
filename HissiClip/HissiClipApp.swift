import SwiftUI

// The App Clip behind the QR code https://hissi.app/app: find a station, see
// whether its elevators work, without installing Hissi. Read-only on purpose —
// no favorites, no widgets, no alerts; those are the app's.
@main
struct HissiClipApp: App {
    var body: some Scene {
        WindowGroup {
            ClipSearchView()
        }
    }
}

// The stations of the bundled seed, decoded and grouped once, off the main
// actor. Neither the search nor the
// nearby list touches the network for its stations.
actor ClipCatalog {
    static let shared = ClipCatalog()

    private var loaded: [ClipStation]?

    func matches(_ query: String) -> [ClipRegion] {
        ClipContent.matches(query, in: stations())
    }

    func nearest(latitude: Double, longitude: Double) -> [NearbyStations.Station] {
        ClipContent.nearest(toLatitude: latitude, longitude: longitude, in: stations())
    }

    func station(named name: String) -> ClipStation? {
        stations().first { $0.name == name }
    }

    private func stations() -> [ClipStation] {
        if let loaded { return loaded }
        let stations = ClipContent.stations(
            in: EquipmentCatalog.overlaid(live: [], seed: SeedCatalog.records)
        )
        loaded = stations
        return stations
    }
}
