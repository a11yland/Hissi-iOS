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
        #if DEBUG
        FeatureToggle.adopt(standingAlerts: BuildChannel.standingAlerts)
        #else
        // TestFlight only. StoreKit answers later; until then the decision
        // of the last launch stands, so a background launch logs its run.
        Task {
            guard let testFlight = await BuildChannel.isTestFlight() else { return }
            FeatureToggle.adopt(standingAlerts: testFlight)
            if testFlight { StandingAlertsController.shared.enable() }
        }
        #endif
        if FeatureToggle.standingAlerts {
            StandingAlertsController.shared.enable()
        }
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
