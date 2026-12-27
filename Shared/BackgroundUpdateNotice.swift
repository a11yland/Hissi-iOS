import Foundation

// The notice above the alert cards when background updates cannot run
// (a11yland/Hissi#40, FR29). Standing alerts and the live status both depend
// on the background task, so the sheet says why they stay quiet. Pure rule:
// the app maps UIApplication.backgroundRefreshStatus and the Low Power Mode
// flag to the inputs and draws the result.
//
// Precedence: Low Power Mode, then a restriction by the system, then the
// user's switch. Only the last offers the link to the settings, because only
// there the user can change something.
//
// Foundation only, tested in HissiTests/Tests/BackgroundUpdateNoticeTests.swift.
// nonisolated: read from the sheet while the targets default to MainActor.
nonisolated enum BackgroundUpdateNotice: Equatable, Sendable {
    // Mirrors UIBackgroundRefreshStatus, without UIKit in Shared/.
    enum Status: Equatable, Sendable {
        case available
        case denied
        case restricted
    }

    case lowPowerMode
    case restricted
    case denied

    // nil when background updates can run.
    static func resolve(lowPowerMode: Bool, status: Status) -> BackgroundUpdateNotice? {
        if lowPowerMode { return .lowPowerMode }
        switch status {
        case .available:  return nil
        case .restricted: return .restricted
        case .denied:     return .denied
        }
    }

    var text: String {
        switch self {
        case .lowPowerMode:
            String(localized: "Der Stromsparmodus pausiert die Hintergrundaktualisierung. Solange er an ist, kommen Alarme und Live-Status nur, während Hissi geöffnet ist.")
        case .restricted:
            String(localized: "Die Hintergrundaktualisierung ist auf diesem Gerät eingeschränkt. Alarme und Live-Status kommen nur, während Hissi geöffnet ist.")
        case .denied:
            String(localized: "Die Hintergrundaktualisierung ist für Hissi ausgeschaltet. Alarme und Live-Status kommen nur, während Hissi geöffnet ist.")
        }
    }

    var offersSettings: Bool {
        self == .denied
    }
}
