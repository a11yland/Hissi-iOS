import Foundation

// URLs a widget or complication hands to its containing app. A complication
// tap can't run anything itself — WidgetKit opens the app and delivers the
// widgetURL to `onOpenURL`, so the URL is the whole contract between the
// two extensions and their apps. No scheme registration is needed for that
// route; the scheme is private vocabulary, not a public entry point.
//
// A widget opens the list it shows (FR23): the favorites widgets the
// favorites, the nearby widget and complication the nearby screen.
//
// The one public entry point is https://hissi.app/app, the link on printed QR
// codes. Without the app it opens the App Clip (HissiClip/); the installed app
// takes the clip's place and has to answer with the same thing, the station
// search. Which app may open it is settled by the site's
// apple-app-site-association file (Hissi-Web) and the associated domains.
nonisolated enum AppDeepLink: Equatable {
    case favorites
    case nearby
    case search

    private static let scheme = "hissi"
    private static let webHost = "hissi.app"
    private static let webPath = "/app"

    var url: URL {
        switch self {
        case .favorites: URL(string: "\(Self.scheme)://favorites")!
        case .nearby: URL(string: "\(Self.scheme)://nearby")!
        case .search: URL(string: "https://\(Self.webHost)\(Self.webPath)")!
        }
    }

    init?(_ url: URL) {
        if url.scheme == "https" {
            // Foundation drops a trailing slash from `path`; parameters
            // (campaign tags) don't matter.
            guard url.host == Self.webHost, url.path == Self.webPath else { return nil }
            self = .search
            return
        }
        guard url.scheme == Self.scheme else { return nil }
        switch url.host {
        case "favorites": self = .favorites
        case "nearby": self = .nearby
        default: return nil
        }
    }
}
