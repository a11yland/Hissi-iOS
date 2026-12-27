import Combine
import Foundation
import UIKit
import UserNotifications

// Standing disruption alerts (a11yland/Hissi#40, FR21a): one local notification
// per check that changed a favorite, from every refresh path. The rules are pure
// (Shared/StandingAlerts.swift); this is the plumbing: baseline, notification,
// tap handling and the test log.
//
// On = the system's notification authorization (iOS has no switch of its own).
// Off = the baseline is dropped, so turning alerts on later starts with a silent
// first check instead of announcing old changes.
@MainActor
final class StandingAlertsController: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = StandingAlertsController()

    // One identifier: a new alert replaces the previous notification, so it
    // always shows the latest change, not a history.
    nonisolated static let requestIdentifier = "standingAlert"
    #if DEBUG
    // `-HissiRequestAlerts YES` asks for the permission once at launch, until
    // the sheet that does it exists.
    static let requestArgument = "HissiRequestAlerts"
    #endif

    private static let baselineKey = "standingAlertBaseline"

    // The system's notification authorization as of the last refreshAuthorization().
    // The alert cards and the bell read it; nothing else writes it.
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    // Alerts are on when the authorization allows posting (no switch of its own).
    @Published private(set) var isOn = false

    // Set when a tap on the notification arrives, possibly before ContentView
    // exists (cold start). ContentView opens it and calls consumePendingLink().
    @Published private(set) var pendingLink: AppDeepLink?

    // Computed: touching the center is notification code, which must not run
    // while the toggle is off (the singleton exists regardless).
    private var center: UNUserNotificationCenter { .current() }
    private let defaults = UserDefaults.standard

    private override init() {
        super.init()
    }

    // App launch, toggle on: takes the taps. DEBUG may ask for the permission.
    func enable() {
        center.delegate = self
        Task { await refreshAuthorization() }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: Self.requestArgument) {
            Task { _ = await requestAuthorization() }
        }
        #endif
    }

    // MARK: - Authorization

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    // Reads the system's state into `authorization` and `isOn`. Called at
    // enable(), after requestAuthorization(), in process(), and when the scene
    // becomes active (the user may have changed it in the Settings app).
    func refreshAuthorization() async {
        guard FeatureToggle.standingAlerts else { return }
        let status = await authorizationStatus()
        authorization = status
        isOn = switch status {
        case .authorized, .provisional: true
        default: false
        }
    }

    func requestAuthorization() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        await refreshAuthorization()
        return granted
    }

    // MARK: - Fan-out

    // Called from RefreshFanOut.distribute for every refresh path. Returns at
    // once when the toggle is off or in demo mode.
    func process(_ elevators: [MonitoredElevator], now: Date = Date()) async {
        guard FeatureToggle.standingAlerts, !DemoMode.isActive else { return }
        await refreshAuthorization()
        guard isOn else {
            defaults.removeObject(forKey: Self.baselineKey)
            return
        }

        let result = StandingAlerts.evaluate(baseline: loadBaseline(), current: elevators, now: now)
        if let baseline = result.baseline {
            storeBaseline(baseline)
        }
        guard let alert = result.alert else { return }

        // A running live status alerts by itself and takes precedence. The
        // baseline has moved above, so the change is announced once.
        guard !LiveActivityController.shared.isRunning else { return }
        // With the app in front the favorites show the change and announce
        // it; a notification would not be presented, and the test log
        // measures what reaches the user while the app is not open.
        guard UIApplication.shared.applicationState != .active else { return }
        await post(alert, elevators: elevators)
    }

    private func post(_ alert: StandingAlert, elevators: [MonitoredElevator]) async {
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = .default
        content.interruptionLevel = alert.isTimeSensitive ? .timeSensitive : .active
        let request = UNNotificationRequest(
            identifier: Self.requestIdentifier,
            content: content,
            trigger: nil
        )
        do {
            try await center.add(request)
        } catch {
            print("Could not post standing alert: \(error)")
            return
        }
        AlertLogStore.record(alert: Self.logEntry(for: alert, in: elevators, postedAt: Date()))
    }

    // The disruption's start is the provider's statusSince of the elevator the
    // alert names: for a breakdown the first out-of-service elevator at that
    // station. Repairs have no start.
    static func logEntry(
        for alert: StandingAlert,
        in elevators: [MonitoredElevator],
        postedAt: Date
    ) -> AlertLog.Entry {
        switch alert {
        case .broke(let station, _):
            let start = elevators
                .first { $0.stationName == station && $0.isWorking == false }?
                .statusSince
            return AlertLog.Entry(postedAt: postedAt, disruptionStart: start, kind: .broke, station: station)
        case .repaired(let station, _):
            return AlertLog.Entry(postedAt: postedAt, disruptionStart: nil, kind: .repaired, station: station)
        }
    }

    // MARK: - Baseline

    private func loadBaseline() -> AlertBaseline? {
        defaults.data(forKey: Self.baselineKey)
            .flatMap { try? JSONDecoder().decode(AlertBaseline.self, from: $0) }
    }

    private func storeBaseline(_ baseline: AlertBaseline) {
        if let data = try? JSONEncoder().encode(baseline) {
            defaults.set(data, forKey: Self.baselineKey)
        }
    }

    // MARK: - Tap

    // ContentView: the link is handled; clear it so it opens once.
    func consumePendingLink() {
        pendingLink = nil
    }

    // Delegate callbacks arrive off the main actor.

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // With the app in front the favorites already show the change.
        []
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.notification.request.identifier == Self.requestIdentifier else { return }
        await MainActor.run {
            self.pendingLink = .favorites
        }
    }
}
