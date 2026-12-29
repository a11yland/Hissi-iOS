import Foundation

// What the data attribution points to — one place for the URLs. The
// elevators come from accessibility.cloud; the station names and locations
// in the bundled seed from DELFI e.V. (via gtfs.de, CC BY 4.0) and the VBB
// (CC BY), whose licenses require naming them (see
// scripts/generate-seed-catalog.py).
enum AttributionLinks {
    static let accessibilityCloud = URL(string: "https://transit.accessibility.cloud")!
    static let sozialhelden = URL(string: "https://sozialhelden.de")!
    static let gtfsDE = URL(string: "https://gtfs.de")!
    static let vbb = URL(string: "https://www.vbb.de")!
    static let ccBy4 = URL(string: "https://creativecommons.org/licenses/by/4.0/")!
}
