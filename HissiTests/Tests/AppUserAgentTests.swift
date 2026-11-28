import Testing
import Foundation
@testable import HissiCore

// Every request names the app, its version and the platform.
@Suite struct AppUserAgentTests {
    @Test func namesAppVersionAndPlatform() {
        #expect(AppUserAgent.make(version: "1.5.0", platform: "iOS") == "Hissi/1.5.0 (iOS)")
        #expect(AppUserAgent.make(version: "1.5.0", platform: "watchOS") == "Hissi/1.5.0 (watchOS)")
    }

    // No version to be had: still Hissi, never an empty slot.
    @Test func missingVersionStillNamesTheApp() {
        #expect(AppUserAgent.make(version: nil, platform: "iOS") == "Hissi (iOS)")
        #expect(AppUserAgent.make(version: "", platform: "iOS") == "Hissi (iOS)")
    }

    @Test func currentValueIsWellFormed() {
        #expect(AppUserAgent.current.hasPrefix("Hissi"))
        #expect(AppUserAgent.current.hasSuffix("(\(AppUserAgent.platform))"))
    }
}
