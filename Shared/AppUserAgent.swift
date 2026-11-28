import Foundation

// The User-Agent of every request the app makes: "Hissi/1.5.0 (iOS)". Without
// it URLSession sends "<process name>/<build> CFNetwork/… Darwin/…" — the
// widget extension under its own name, the version nowhere. A data provider
// should be able to tell whose requests these are, and which version sent
// them. Same shape as Hissi-Android ("Hissi/1.5 (Android)").
nonisolated enum AppUserAgent {
    static let current = make(
        version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
        platform: platform
    )

    // Pure, unit-tested. A missing version (a bundle without one, the test
    // package) still names the app.
    static func make(version: String?, platform: String) -> String {
        guard let version, !version.isEmpty else { return "Hissi (\(platform))" }
        return "Hissi/\(version) (\(platform))"
    }

    // Where the app runs, not which target asks: the widget extension is
    // "iOS", the complication "watchOS".
    static var platform: String {
        #if os(watchOS)
        "watchOS"
        #elseif targetEnvironment(macCatalyst) || os(macOS)
        "macOS"
        #else
        "iOS"
        #endif
    }
}
