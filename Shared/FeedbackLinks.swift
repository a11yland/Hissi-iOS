import Foundation

// Where feedback goes: the shared issue tracker of both apps and hissi.app's
// support page, which lists the e-mail address for everyone without a GitHub
// account. Pure and unit-tested; the app passes its language
// (`Bundle.main.preferredLocalizations.first`) and what it runs on.
nonisolated enum FeedbackLinks {
    // The "Barriere melden" issue form of a11yland/Hissi, German for German
    // and English otherwise. The form sets the `a11y` label for every
    // reporter (a `labels=` link only works for people with triage rights);
    // maintainers add `iOS`. `appInfo` fills the form's "App, Gerät und
    // System" field, so nobody has to look up versions.
    static func reportBarrier(language: String?, appInfo: String) -> URL {
        let template = language == "de" ? "barriere-melden.yml" : "report-a-barrier.yml"
        var components = URLComponents(string: "https://github.com/a11yland/Hissi/issues/new")!
        // Encoded by hand: URLComponents leaves "+" and "&" in a value as
        // they are, and GitHub would read them as a space and a new field.
        components.percentEncodedQuery = "template=\(template)&app=\(appInfo.addingPercentEncoding(withAllowedCharacters: unreserved)!)"
        return components.url!
    }

    // "Hissi 1.7.0 (412), iPhone, iOS 26.2" — the device category, not its
    // name: nothing personal goes into a public issue.
    static func appInfo(version: String?, build: String?, model: String, osName: String, osVersion: String) -> String {
        var app = "Hissi"
        if let version, !version.isEmpty { app += " \(version)" }
        if let build, !build.isEmpty { app += " (\(build))" }
        return "\(app), \(model), \(osName) \(osVersion)"
    }

    // The English page for English, the German one for everything else —
    // German is the app's source language.
    static func support(language: String?) -> URL {
        language == "en"
            ? URL(string: "https://hissi.app/en/support/")!
            : URL(string: "https://hissi.app/support/")!
    }

    // The rating page of the App Store listing (Hissi-Web's appStoreID). It
    // opens the store app, where the rating is written.
    static let rateApp = URL(string: "https://apps.apple.com/app/id6817517722?action=write-review")!

    // RFC 3986 unreserved characters; everything else in a query value is
    // percent-encoded.
    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
}
