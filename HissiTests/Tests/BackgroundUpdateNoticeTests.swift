import Testing
@testable import HissiCore

// The notice above the standing alerts and the live status (FR29): which
// cause is shown when several apply, and which one offers the settings link.
@Suite struct BackgroundUpdateNoticeTests {
    @Test func nothingWhenBackgroundUpdatesRun() {
        #expect(BackgroundUpdateNotice.resolve(lowPowerMode: false, status: .available) == nil)
    }

    @Test func deniedShowsTheSwitchedOffNotice() {
        #expect(BackgroundUpdateNotice.resolve(lowPowerMode: false, status: .denied) == .denied)
    }

    @Test func restrictedByTheSystem() {
        #expect(BackgroundUpdateNotice.resolve(lowPowerMode: false, status: .restricted) == .restricted)
    }

    @Test func lowPowerModeOnItsOwn() {
        #expect(BackgroundUpdateNotice.resolve(lowPowerMode: true, status: .available) == .lowPowerMode)
    }

    // Low Power Mode wins over both statuses: it is the one the user can end
    // without a settings change, and it explains the others away.
    @Test func lowPowerModeWinsOverRestrictedAndDenied() {
        #expect(BackgroundUpdateNotice.resolve(lowPowerMode: true, status: .restricted) == .lowPowerMode)
        #expect(BackgroundUpdateNotice.resolve(lowPowerMode: true, status: .denied) == .lowPowerMode)
    }

    @Test func onlyDeniedOffersTheSettingsLink() {
        #expect(BackgroundUpdateNotice.denied.offersSettings)
        #expect(!BackgroundUpdateNotice.restricted.offersSettings)
        #expect(!BackgroundUpdateNotice.lowPowerMode.offersSettings)
    }

    @Test func textsAreTheGermanKeysInTests() {
        #expect(BackgroundUpdateNotice.lowPowerMode.text.hasPrefix("Der Stromsparmodus pausiert"))
        #expect(BackgroundUpdateNotice.restricted.text.hasPrefix("Die Hintergrundaktualisierung ist auf diesem Gerät eingeschränkt."))
        #expect(BackgroundUpdateNotice.denied.text.hasPrefix("Die Hintergrundaktualisierung ist für Hissi ausgeschaltet."))
    }
}
