import SwiftUI

// "In der Nähe" block on the recents screen: a priming button until the
// user opts in, then the stations within walking distance (on-device sort
// over the catalog snapshot) as tappable rows that open the station.
// The radius is said out loud in the header, so an empty list reads as
// "nothing within reach" rather than as a failure.
//
// Statuses land in two phases, like the search: the snapshot renders
// instantly and may be stale or status-less (first launch previews from the
// seed), then one targeted request over exactly the shown stations' elevators
// re-states the rows. A failed refresh keeps what is on screen — nearby is a
// suggestion, not a core flow.
struct NearbyStationsSection: View {
    @ObservedObject var location: LocationProvider
    let onSelect: (NearbySelection) -> Void

    @State private var stations: [NearbyStations.Station] = []
    // What the rows were built from: the catalog records by id, the last
    // status answer on top, and when that answer came.
    @State private var records: [String: AccessibilityCloudClient.Equipment] = [:]
    @State private var fresh: [String: AccessibilityCloudClient.Equipment] = [:]
    @State private var refreshedAt: Date?
    // Phase 1 has landed for the current fix — before that an empty list is
    // "not loaded yet", not "nothing within reach".
    @State private var hasLoaded = false
    @State private var isRefreshingStatus = false

    // "1 km", localized like the row distances.
    private var radiusLabel: String {
        Measurement(value: NearbyStations.walkingRadiusMeters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            switch location.state {
            case .idle:
                Button {
                    location.locate()
                } label: {
                    Label("Stationen in der Nähe anzeigen", systemImage: "location")
                        .font(.subheadline)
                }
                .buttonStyle(.bordered)
                // 44 pt tall — WCAG 2.5.5 (AAA) target size.
                .controlSize(.large)

            case .locating:
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Standort wird ermittelt …")
                        .font(.footnote)
                        .foregroundStyle(Color.hissiTextSecondary)
                }
                .accessibilityElement(children: .combine)

            case .denied:
                VStack(alignment: .leading, spacing: 6) {
                    Text("Standortzugriff ist deaktiviert – erlaube ihn in den Einstellungen.")
                        .font(.footnote)
                        .foregroundStyle(Color.hissiTextSecondary)
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        Link(destination: url) {
                            Label("Einstellungen öffnen", systemImage: "gear")
                                .font(.subheadline)
                        }
                        // 44 pt tall — WCAG 2.5.5 (AAA) target size, like
                        // the nearby button it stands in for.
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }
                }

            case .located(let latitude, let longitude):
                VStack(spacing: 0) {
                    if hasLoaded, stations.isEmpty {
                        NoticeCard(text: "Keine Station mit Aufzug in der Nähe gefunden.", systemImage: "location.slash")
                    }
                    ForEach(stations) { station in
                        Button {
                            onSelect(selection(for: station))
                        } label: {
                            NearbyStationRow(station: station)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("nearbyStation.\(station.status)")
                        if station.id != stations.last?.id {
                            Divider().overlay(Color.hissiSeparator)
                        }
                    }
                }
                .task(id: location.state) {
                    await load(latitude: latitude, longitude: longitude)
                }
            }
        }
        .onAppear {
            // Permission already granted in an earlier session: no button
            // ceremony, locate straight away.
            if location.state == .idle, location.isAuthorized { location.locate() }
        }
    }

    // Title and radius are the section's heading (VoiceOver rotor); the
    // refresh note is a separate element, so the heading reads the same
    // whether or not a refresh is out. Each pair sits side by side while it
    // fits and stacks at the larger text sizes instead of squeezing every
    // text into a narrow column.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                heading
                refreshNote
            }
            VStack(alignment: .leading, spacing: 4) {
                heading
                refreshNote
            }
        }
    }

    private var heading: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { headingTexts }
            VStack(alignment: .leading, spacing: 2) { headingTexts }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        // The screenshot test waits for the settled header.
        .accessibilityIdentifier(isRefreshingStatus ? "nearbyHeader.refreshing" : "nearbyHeader")
    }

    @ViewBuilder
    private var headingTexts: some View {
        Text("In der Nähe")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.hissiTextSecondary)
        Text("bis \(radiusLabel) zu Fuß")
            .font(.footnote)
            .foregroundStyle(Color.hissiTextSecondary)
    }

    // The shown statuses are the snapshot's and the refresh is still out —
    // without this a stale row would look final.
    @ViewBuilder
    private var refreshNote: some View {
        if isRefreshingStatus {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Status wird aktualisiert …")
                    .font(.footnote)
                    .foregroundStyle(Color.hissiTextSecondary)
            }
            .accessibilityElement(children: .combine)
            .announceOnAppear("Status wird aktualisiert …")
        }
    }

    private func selection(for station: NearbyStations.Station) -> NearbySelection {
        NearbySelection(
            station: station,
            records: records.filter { id, _ in station.elevators.contains { $0.id == id } },
            fresh: fresh,
            refreshedAt: refreshedAt
        )
    }

    private func load(latitude: Double, longitude: Double) async {
        // Phase 1, instant: names, distances and whatever statuses the
        // snapshot carries. On the very first launch there is no snapshot yet
        // and the seed previews the names, all statuses unknown.
        hasLoaded = false
        let catalog = await EquipmentCatalog.shared.snapshot()
            ?? EquipmentCatalog.overlaid(live: [], seed: SeedCatalog.records)
        guard !Task.isCancelled else { return }
        let nearby = NearbyStations.nearest(
            toLatitude: latitude, longitude: longitude, in: catalog
        )
        let shownIds = NearbyStations.elevatorIds(of: nearby)
        records = Dictionary(
            catalog.filter { shownIds.contains($0.id) }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        fresh = [:]
        refreshedAt = nil
        withAnimation {
            stations = nearby
            hasLoaded = true
        }
        guard !nearby.isEmpty else { return }

        // Phase 2, fresh: one targeted request covers every elevator of the
        // handful of shown stations (a still-fresh catalog cache answers it
        // for free). Seed ids bridge to their live records on the way.
        isRefreshingStatus = true
        defer {
            if !Task.isCancelled { withAnimation { isRefreshingStatus = false } }
        }
        let answer = await EquipmentCatalog.shared.equipment(for: shownIds)
        guard !Task.isCancelled else { return }
        fresh = answer
        refreshedAt = answer.isEmpty ? nil : Date()
        // A failed request leaves the rows unknown rather than at the
        // snapshot's possibly old status.
        withAnimation { stations = NearbyStations.afterRefresh(nearby, with: answer) }
    }
}

// One suggestion: station, its lifts' verdict, distance. Sorted by distance
// only — the status is what the row says, never where it sits, so a landing
// refresh can't reshuffle the list under the user's finger.
private struct NearbyStationRow: View {
    let station: NearbyStations.Station

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "tram")
                .font(.subheadline)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(station.name)
                    .font(.subheadline)
                    .lineLimit(2)

                HStack(spacing: 4) {
                    // Shape carries the status, colour only reinforces it.
                    Image(systemName: station.status.symbolName)
                        .font(.caption2)
                        .contentTransition(.symbolEffect(.replace))
                        .animation(.default, value: station.status)
                        .foregroundStyle(station.status.symbolColor)
                        .accessibilityHidden(true)
                    Text(station.statusLabel)
                        .font(.caption)
                        .lineLimit(2)
                }
                .foregroundStyle(station.status.textColor)
            }

            Spacer()

            Text(distanceLabel(station.distanceMeters))
                .font(.footnote)
                .foregroundStyle(Color.hissiTextSecondary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    // "350 m" / "1,2 km", localized.
    private func distanceLabel(_ meters: Double) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }
}
