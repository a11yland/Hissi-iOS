import Foundation
import Testing
@testable import HissiCore

@Suite struct FeedbackLinksTests {
    private let info = "Hissi 1.7.0 (412), iPhone, iOS 26.2"

    @Test func reportOpensTheGermanFormForGerman() {
        #expect(FeedbackLinks.reportBarrier(language: "de", appInfo: info).absoluteString
            == "https://github.com/a11yland/Hissi/issues/new?template=barriere-melden.yml&app=Hissi%201.7.0%20%28412%29%2C%20iPhone%2C%20iOS%2026.2")
    }

    @Test func reportOpensTheEnglishFormOtherwise() {
        #expect(FeedbackLinks.reportBarrier(language: "en", appInfo: info).absoluteString
            == "https://github.com/a11yland/Hissi/issues/new?template=report-a-barrier.yml&app=Hissi%201.7.0%20%28412%29%2C%20iPhone%2C%20iOS%2026.2")
        for language in ["fr", nil] {
            #expect(FeedbackLinks.reportBarrier(language: language, appInfo: info).absoluteString.contains("template=report-a-barrier.yml&"))
        }
    }

    // "+" and "&" would otherwise read as a space and a new field.
    @Test func appInfoSurvivesTheQuery() throws {
        let value = "Hissi 1.7 + beta & co=1, iPad, iPadOS 26.2 ü"
        let url = FeedbackLinks.reportBarrier(language: "de", appInfo: value)
        #expect(url.query?.contains("+") == false)
        #expect(url.query?.components(separatedBy: "&").count == 2)
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(items.first { $0.name == "app" }?.value == value)
    }

    @Test func appInfoNamesAppDeviceAndSystem() {
        #expect(FeedbackLinks.appInfo(version: "1.7.0", build: "412", model: "iPhone", osName: "iOS", osVersion: "26.2") == info)
        #expect(FeedbackLinks.appInfo(version: "1.7.0", build: nil, model: "iPad", osName: "iPadOS", osVersion: "26.2") == "Hissi 1.7.0, iPad, iPadOS 26.2")
        #expect(FeedbackLinks.appInfo(version: nil, build: "", model: "iPhone", osName: "iOS", osVersion: "26.2") == "Hissi, iPhone, iOS 26.2")
    }

    @Test func supportPageFollowsTheAppLanguage() {
        #expect(FeedbackLinks.support(language: "en").absoluteString == "https://hissi.app/en/support/")
        #expect(FeedbackLinks.support(language: "de").absoluteString == "https://hissi.app/support/")
    }

    // German is the source language, so anything else gets the German page.
    @Test func otherLanguagesGetTheGermanSupportPage() {
        #expect(FeedbackLinks.support(language: "fr").absoluteString == "https://hissi.app/support/")
        #expect(FeedbackLinks.support(language: nil).absoluteString == "https://hissi.app/support/")
    }

    @Test func rateAppOpensTheWriteReviewPage() {
        #expect(FeedbackLinks.rateApp.absoluteString == "https://apps.apple.com/app/id6817517722?action=write-review")
    }
}
