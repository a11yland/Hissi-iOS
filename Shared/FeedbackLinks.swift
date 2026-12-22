import Foundation

// Where feedback goes: the shared issue tracker of both apps and hissi.app's
// support page, which lists the e-mail address for everyone without a GitHub
// account. Pure and unit-tested; the app passes its language
// (`Bundle.main.preferredLocalizations.first`).
nonisolated enum FeedbackLinks {
    static let reportBarrier = URL(string: "https://github.com/a11yland/Hissi/issues/new?labels=a11y,iOS")!

    // The English page for English, the German one for everything else —
    // German is the app's source language.
    static func support(language: String?) -> URL {
        language == "en"
            ? URL(string: "https://hissi.app/en/support/")!
            : URL(string: "https://hissi.app/support/")!
    }
}
