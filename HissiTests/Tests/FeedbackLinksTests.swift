import Foundation
import Testing
@testable import HissiCore

@Suite struct FeedbackLinksTests {
    @Test func supportPageFollowsTheAppLanguage() {
        #expect(FeedbackLinks.support(language: "en").absoluteString == "https://hissi.app/en/support/")
        #expect(FeedbackLinks.support(language: "de").absoluteString == "https://hissi.app/support/")
    }

    // German is the source language, so anything else gets the German page.
    @Test func otherLanguagesGetTheGermanSupportPage() {
        #expect(FeedbackLinks.support(language: "fr").absoluteString == "https://hissi.app/support/")
        #expect(FeedbackLinks.support(language: nil).absoluteString == "https://hissi.app/support/")
    }

    @Test func reportGoesToTheSharedTracker() {
        #expect(FeedbackLinks.reportBarrier.absoluteString == "https://github.com/a11yland/Hissi/issues/new?labels=a11y,iOS")
    }
}
