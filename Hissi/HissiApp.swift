//
//  HissiApp.swift
//  Hissi
//

import AppIntents
import SwiftUI

@main
struct HissiApp: App {
    init() {
        DemoMode.adoptLaunchArguments()
        FeatureToggle.adopt(standingAlerts: BuildChannel.standingAlerts)
        if FeatureToggle.standingAlerts {
            StandingAlertsController.shared.enable()
        }
        #if targetEnvironment(macCatalyst) && !DEBUG
        // The receipt check does not work on Mac Catalyst: adopt StoreKit's
        // answer when it arrives.
        Task {
            guard let sandbox = await BuildChannel.isTestFlightOnMac() else { return }
            FeatureToggle.adopt(standingAlerts: sandbox)
            if sandbox { StandingAlertsController.shared.enable() }
        }
        #endif
        WatchSync.shared.start()
        BackgroundRefreshManager.register()
        // The parameterized App Shortcut ("⟨Aufzug⟩ in Hissi prüfen") only
        // works once the system has fetched the favorites at least once, so
        // publish them on every launch — not just when they change.
        HissiShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
