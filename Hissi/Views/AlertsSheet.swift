import SwiftUI
import UIKit

// The one sheet behind the bell, with the standing-alerts toggle on
// (a11yland/Hissi#40, FR28): the disruption alerts and the live status, each
// as a card under its title. Built beside LiveStatusSheet, which the toggle
// off keeps showing; the live status card is the same view (LiveStatusCard).
//
// Top to bottom: the notice when background updates cannot run (FR29), which
// both cards depend on; "Dauerhaft" (the notifications, the system's switch);
// "Für die Fahrt (Live-Status)" where Live Activities exist.
//
// The state is read from the system, never kept here: the authorization from
// StandingAlertsController, the background state when the sheet appears and
// whenever the app or the Low Power Mode changes while it is open.
struct AlertsSheet: View {
    @ObservedObject var service: ElevatorMonitorService
    @ObservedObject var liveStatus: LiveActivityController
    @ObservedObject private var alerts = StandingAlertsController.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    // Same sheet mechanics as LiveStatusSheet: a measured detent.
    @State private var contentHeight: CGFloat = 240
    @State private var notice: BackgroundUpdateNotice?

    // Mac Catalyst has no Live Activities: the card is left out there.
    private var showsLiveCard: Bool {
        liveStatus.areActivitiesEnabled || liveStatus.isRunning
    }

    var body: some View {
        // Scrollable for the same reason as LiveStatusSheet: at the largest
        // text sizes the cards outgrow the screen.
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Störungsalarme")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Text("Fertig")
                            .font(.body.weight(.semibold))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("doneButton")
                }
                if let notice {
                    NoticeCard(
                        verbatim: notice.text,
                        systemImage: notice.symbolName,
                        action: notice.offersSettings
                            ? NoticeCard.Action(title: "Einstellungen öffnen") { open(UIApplication.openSettingsURLString) }
                            : nil
                    )
                }
                standingCard
                if showsLiveCard {
                    AlertsCard(title: "Für die Fahrt (Live-Status)") {
                        LiveStatusCard(service: service, liveStatus: liveStatus)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 13)
            .padding(.bottom, 16)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(contentHeight)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.hissiBackground)
        .onAppear {
            Task { await alerts.refreshAuthorization() }
            refreshNotice()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await alerts.refreshAuthorization() }
            refreshNotice()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.backgroundRefreshStatusDidChangeNotification)) { _ in
            refreshNotice()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            refreshNotice()
        }
    }

    // MARK: - Dauerhaft

    private var standingCard: some View {
        AlertsCard(title: "Dauerhaft") {
            switch alerts.authorization {
            case .notDetermined: notAsked
            case .authorized, .provisional: on
            default: off
            }
        }
    }

    // Not asked yet: the explanation and the one button that asks.
    private var notAsked: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Self.explanation)
                .font(.footnote)
                .foregroundStyle(Color.hissiTextSecondary)
            Button {
                Task { _ = await alerts.requestAuthorization() }
            } label: {
                Text("Einschalten")
                    .prominentButtonLabel()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    // On: the state in words and a symbol, then how to switch it off.
    private var on: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("An", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
            Text(Self.explanation)
                .font(.footnote)
                .foregroundStyle(Color.hissiTextSecondary)
            Text("Ausschalten kannst du die Mitteilungen in den Einstellungen.")
                .font(.footnote)
                .foregroundStyle(Color.hissiTextSecondary)
            settingsButton
        }
    }

    // Off in the system settings: the state, one sentence, the way there.
    private var off: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("In den Einstellungen aus", systemImage: "bell.slash")
                .font(.subheadline.weight(.semibold))
            Text("Mitteilungen für Hissi sind ausgeschaltet.")
                .font(.footnote)
                .foregroundStyle(Color.hissiTextSecondary)
            settingsButton
        }
    }

    private var settingsButton: some View {
        Button("Einstellungen öffnen") {
            open(UIApplication.openNotificationSettingsURLString)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }

    // The same text in the first two states, in one place.
    private static var explanation: LocalizedStringKey {
        "Hissi prüft deine Favoriten etwa alle 30 Minuten im Hintergrund und meldet sich, wenn ein Aufzug ausfällt oder wieder läuft. Wann das geschieht, bestimmt iOS – Meldungen können deshalb später kommen. In den Nächten auf Montag bis Freitag bleibt es von 0 bis 5 Uhr still."
    }

    // MARK: - Background state

    private func refreshNotice() {
        notice = BackgroundUpdateNotice.resolve(
            lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
            status: Self.backgroundStatus
        )
    }

    private static var backgroundStatus: BackgroundUpdateNotice.Status {
        switch UIApplication.shared.backgroundRefreshStatus {
        case .available: .available
        case .denied: .denied
        // .restricted, and a status UIKit adds later: the notice names a
        // restriction rather than showing nothing.
        default: .restricted
        }
    }

    private func open(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        openURL(url)
    }
}

// A card with its title as a heading inside it (header trait, so the rotor's
// "Headings" reaches it). One surface, as in LiveStatusSheet.
private struct AlertsCard<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.hissiSurface, in: RoundedRectangle(cornerRadius: 12))
    }
}

private extension BackgroundUpdateNotice {
    var symbolName: String {
        switch self {
        case .lowPowerMode: "battery.25percent"
        case .restricted, .denied: "exclamationmark.triangle"
        }
    }
}
