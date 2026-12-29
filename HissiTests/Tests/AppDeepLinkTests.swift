import Foundation
import Testing
@testable import HissiCore

// The URL is the whole contract between the widget extensions and their apps
// (FR23): a typo in a host would only show on a device.
@Suite struct AppDeepLinkTests {
    @Test func favoritesWidgetOpensTheFavorites() throws {
        #expect(AppDeepLink.favorites.url.absoluteString == "hissi://favorites")
        #expect(AppDeepLink(try #require(URL(string: "hissi://favorites"))) == .favorites)
    }

    @Test func nearbyWidgetOpensTheNearbyScreen() throws {
        #expect(AppDeepLink.nearby.url.absoluteString == "hissi://nearby")
        #expect(AppDeepLink(try #require(URL(string: "hissi://nearby"))) == .nearby)
    }

    @Test func everyLinkSurvivesTheRoundTrip() {
        for link in [AppDeepLink.favorites, .nearby, .search] {
            #expect(AppDeepLink(link.url) == link)
        }
    }

    // The QR code's address: what the App Clip opens for has to open the same
    // in the installed app.
    @Test(arguments: [
        "https://hissi.app/app", "https://hissi.app/app/", "https://hissi.app/app?utm_medium=qr",
    ])
    func printedCodeOpensTheSearch(_ address: String) throws {
        #expect(AppDeepLink(try #require(URL(string: address))) == .search)
    }

    @Test(arguments: [
        "https://hissi.app/", "https://hissi.app/apple", "https://hissi.app/app/x",
        "https://example.com/app", "http://hissi.app/app",
    ])
    func otherWebAddressesAreNoLink(_ address: String) throws {
        #expect(AppDeepLink(try #require(URL(string: address))) == nil)
    }

    @Test func unknownHostOrSchemeIsNoLink() throws {
        #expect(AppDeepLink(try #require(URL(string: "hissi://search"))) == nil)
        #expect(AppDeepLink(try #require(URL(string: "hissi://"))) == nil)
        #expect(AppDeepLink(try #require(URL(string: "https://favorites"))) == nil)
    }
}
