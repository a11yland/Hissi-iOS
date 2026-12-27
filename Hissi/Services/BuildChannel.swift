import Foundation
import StoreKit

// Decides the feature toggles at launch (FeatureToggle.adopt). DEBUG builds
// follow a launch argument; Release builds are on in TestFlight only.
nonisolated enum BuildChannel {
    static var standingAlerts: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: FeatureToggle.standingAlertsArgument)
        #else
        isTestFlight
        #endif
    }

    // TestFlight installs carry a sandbox receipt. Not reliable on Mac
    // Catalyst, where isTestFlightOnMac resolves it instead.
    static var isTestFlight: Bool {
        Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
    }

    // Mac Catalyst: StoreKit's answer, nil when it gives none. Apple's
    // AppStore.Environment doc: "Sandbox" for the App Store Sandbox and apps
    // downloaded from TestFlight. Reads AppTransaction.shared only; refresh()
    // can prompt for a sign-in and is not called.
    static func isTestFlightOnMac() async -> Bool? {
        let result = try? await AppTransaction.shared
        guard case .verified(let transaction)? = result else { return nil }
        return transaction.environment == .sandbox
    }
}
