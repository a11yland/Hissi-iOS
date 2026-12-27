import Foundation
import StoreKit

// Decides the feature toggles at launch (FeatureToggle.adopt). DEBUG builds
// follow a launch argument. Release builds are on in TestFlight only, which
// StoreKit answers asynchronously: until then, and when it gives no answer,
// the decision of the last launch stands.
nonisolated enum BuildChannel {
    #if DEBUG
    static var standingAlerts: Bool {
        UserDefaults.standard.bool(forKey: FeatureToggle.standingAlertsArgument)
    }
    #endif

    // nil when StoreKit gives no verified answer. AppStore.Environment is
    // `.sandbox` for the App Store sandbox and for apps from TestFlight, on
    // iOS and on the Mac. Reads AppTransaction.shared only; refresh() can
    // prompt for a sign-in and is not called.
    static func isTestFlight() async -> Bool? {
        guard case .verified(let transaction)? = try? await AppTransaction.shared else { return nil }
        return transaction.environment == .sandbox
    }
}
