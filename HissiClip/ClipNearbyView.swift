import SwiftUI

// The stations within walking distance with their verdict, as in the app's
// "In der Nähe". Opened by a tap that also asks for the location; whoever
// declines goes back and types the name. iOS drops the clip's permission
// every night, so the question can come again.
struct ClipNearbyView: View {
    @ObservedObject var location: LocationProvider

    @Environment(\.scenePhase) private var scenePhase
    // nil until the current position has been looked up.
    @State private var stations: [NearbyStations.Station]?
    @State private var routes: [String: ClipStation] = [:]
    @State private var isRefreshing = false
    @State private var refreshedAt: Date?

    private var radius: String {
        Measurement(value: NearbyStations.walkingRadiusMeters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }

    var body: some View {
        List {
            if isRefreshing { RefreshingNotice() }
            Section {
                content
            } header: {
                Text("Im Umkreis von \(radius)")
                    .textCase(nil)
                    .foregroundStyle(Color.hissiTextSecondary)
                    .accessibilityAddTraits(.isHeader)
            }
            .hissiRows()
        }
        .hissiList()
        .navigationTitle("In deiner Nähe")
        // Back after a while: neither the position nor the status holds.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, let refreshedAt,
                  Date().timeIntervalSince(refreshedAt) >= RefreshInterval.cacheReuseSeconds
            else { return }
            location.locate()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch location.state {
        case .idle:
            // The fix failed. Spoken, like every outcome of the lookup: the
            // list changes without a tap, and VoiceOver would not say so.
            Text("Standort nicht verfügbar")
                .announceOnAppear("Standort nicht verfügbar")
            Button {
                location.locate()
            } label: {
                Text("Erneut versuchen")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }

        case .locating:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Standort wird ermittelt …")
            }
            .accessibilityElement(children: .combine)

        case .denied:
            Text("Standortzugriff ist deaktiviert – erlaube ihn in den Einstellungen.")
                .announceOnAppear("Standortzugriff ist deaktiviert – erlaube ihn in den Einstellungen.")
            if let url = URL(string: UIApplication.openSettingsURLString) {
                Link(destination: url) {
                    Label("Einstellungen öffnen", systemImage: "gear")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }

        case .located(let latitude, let longitude):
            Group {
                if let stations {
                    if stations.isEmpty {
                        Label("Keine Station mit Aufzug in der Nähe gefunden.", systemImage: "location.slash")
                    }
                    ForEach(stations) { station in
                        if let route = routes[station.name] {
                            NavigationLink(value: ClipRoute.station(route)) {
                                NearbyStationRow(station: station)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("clipNearbyStation")
                        }
                    }
                } else {
                    ProgressView()
                        .accessibilityLabel("Suche läuft")
                }
            }
            .task(id: location.state) { await load(latitude: latitude, longitude: longitude) }
        }
    }

    // Names and distances at once, then one request for the shown stations.
    // After a failed one every row stays unknown.
    private func load(latitude: Double, longitude: Double) async {
        let nearby = await ClipCatalog.shared.nearest(latitude: latitude, longitude: longitude)
        var found: [String: ClipStation] = [:]
        for station in nearby {
            found[station.name] = await ClipCatalog.shared.station(named: station.name)
        }
        guard !Task.isCancelled else { return }
        routes = found
        stations = nearby
        refreshedAt = Date()
        guard !nearby.isEmpty else {
            announce(count: 0)
            return
        }

        isRefreshing = true
        defer { isRefreshing = false }
        let answer = await EquipmentCatalog.shared.equipment(for: NearbyStations.elevatorIds(of: nearby))
        guard !Task.isCancelled else { return }
        withAnimation { stations = NearbyStations.afterRefresh(nearby, with: answer) }
        refreshedAt = Date()
        // After the statuses, so it follows "Status wird aktualisiert …" and
        // the rows it leads to are the final ones.
        announce(count: nearby.count)
    }

    // The outcome of the lookup, in the words of the search.
    private func announce(count: Int) {
        let message = switch count {
        case 0:  String(localized: "Keine Station mit Aufzug in der Nähe gefunden.")
        case 1:  String(localized: "1 Station gefunden")
        default: String(localized: "\(count) Stationen gefunden")
        }
        AccessibilityNotification.Announcement(message).post()
    }
}
