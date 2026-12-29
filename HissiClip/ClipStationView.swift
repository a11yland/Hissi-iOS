import StoreKit
import SwiftUI

// One station: the verdict over all its elevators, when it was checked, and
// the elevators themselves. The rows open nothing and have no favorite star.
struct ClipStationView: View {
    let station: ClipStation

    @Environment(\.scenePhase) private var scenePhase
    @State private var answer: [String: AccessibilityCloudClient.Equipment]?
    // When the shown answer came in; nil after a failed request.
    @State private var checkedAt: Date?
    @State private var isRefreshing = false

    var body: some View {
        List {
            Section {
                header
            }
            .hissiRows()

            if let answer {
                if answer.isEmpty { failure }
                elevators(answer)
                ClipAppSection()
            } else {
                RefreshingNotice()
            }
        }
        .hissiList()
        // The name stands in the header, where it can wrap; the bar's copy
        // would be cut off at larger text sizes.
        .navigationTitle(station.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await refresh() }
                } label: {
                    Label("Aktualisieren", systemImage: "arrow.clockwise")
                }
                .disabled(isRefreshing)
            }
        }
        .refreshable { await refresh() }
        .task { await refresh() }
        // The clip may have been in the background for hours.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            if let checkedAt, Date().timeIntervalSince(checkedAt) < RefreshInterval.cacheReuseSeconds { return }
            Task { await refresh() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(station.name)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            if let answer {
                let rollup = ClipContent.rollup(of: station, answer: answer)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: rollup.status.symbolName)
                        .foregroundStyle(rollup.status.symbolColor)
                        .accessibilityHidden(true)
                    Text(rollup.statusLabel)
                        .fontWeight(.semibold)
                        .foregroundStyle(rollup.status.textColor)
                }
                .accessibilityIdentifier("clipVerdict")
            }
            if let checkedAt {
                TimelineView(.everyMinute) { context in
                    Text("Geprüft \(MonitoredElevator.relativeTime(since: checkedAt, now: context.date))")
                        .font(.footnote)
                        .foregroundStyle(Color.hissiTextSecondary)
                        .accessibilityLabel(
                            "Geprüft \(MonitoredElevator.relativeTime(since: checkedAt, now: context.date, spoken: true))"
                        )
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var failure: some View {
        Section {
            Label(
                "Status konnte nicht geladen werden. Prüfe deine Internetverbindung.",
                systemImage: "exclamationmark.triangle.fill"
            )
            Button {
                Task { await refresh() }
            } label: {
                Text("Erneut versuchen")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .disabled(isRefreshing)
        }
        .hissiRows()
    }

    private func elevators(_ answer: [String: AccessibilityCloudClient.Equipment]) -> some View {
        let group = ClipContent.group(of: station, answer: answer)
        return Section {
            ForEach(group.sections) { section in
                if group.sections.count > 1 {
                    NetworkSubheader(network: section.network)
                }
                ForEach(section.elevators) { elevator in
                    ElevatorRowView(elevator: elevator)
                }
            }
        }
        .hissiRows()
    }

    // In a task of its own: pull-to-refresh cancels its task when the list
    // changes under it, which would read as a failed request.
    private func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        await Task {
            let fresh = await EquipmentCatalog.shared.equipment(for: station.elevatorIds)
            withAnimation {
                answer = fresh
                checkedAt = fresh.isEmpty ? nil : Date()
                isRefreshing = false
            }
            let message = fresh.isEmpty
                ? String(localized: "Status konnte nicht geladen werden. Prüfe deine Internetverbindung.")
                : ClipContent.rollup(of: station, answer: fresh).statusLabel
            AccessibilityNotification.Announcement(message).post()
        }.value
    }
}

// The way to the full app: Apple's own overlay with the App Store button,
// shown on request only. The start screen also says what the app adds; under
// a station the button stands alone, so the status stays in front.
struct ClipAppSection: View {
    var showsFeatures = false

    @State private var showsOverlay = false

    var body: some View {
        Section {
            // The clip's one call to action: filled, as wide as the card, and
            // first, with what the app adds below it.
            Button {
                showsOverlay = true
            } label: {
                Text("Hissi-App laden")
                    .frame(maxWidth: .infinity)
                    .prominentButtonLabel()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .appStoreOverlay(isPresented: $showsOverlay) {
                SKOverlay.AppClipConfiguration(position: .bottom)
            }
            // One card with the button, not two rows.
            .listRowSeparator(.hidden)
            if showsFeatures {
                Text("Favoriten, Widgets, Apple Watch, Siri, CarPlay, Benachrichtigungen und bisherige Störungen gibt es in der Hissi-App.")
                    .font(.subheadline)
                    .foregroundStyle(Color.hissiTextSecondary)
            }
        }
        .hissiRows()
    }
}
