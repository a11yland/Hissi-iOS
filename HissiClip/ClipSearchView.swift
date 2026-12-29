import SwiftUI

enum ClipRoute: Hashable {
    case nearby
    case station(ClipStation)
}

// The clip's start: the station search, with what the clip is for and where
// its data comes from while nothing is typed.
struct ClipSearchView: View {
    @StateObject private var location = LocationProvider()
    @State private var path: [ClipRoute] = []
    @State private var query = ""
    // nil until the first search has answered.
    @State private var regions: [ClipRegion]?

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.hissiBackground.ignoresSafeArea())
                .navigationTitle("Aufzugstatus")
                .navigationDestination(for: ClipRoute.self) { route in
                    switch route {
                    case .nearby:               ClipNearbyView(location: location)
                    case .station(let station): ClipStationView(station: station)
                    }
                }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Station finden")
        .autocorrectionDisabled()
        .task(id: query) { await search() }
        // Every scan starts at the search: a station left open from last time
        // must not pass for the one the person is standing at. The query
        // stays, so the way back to it is one tap.
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { _ in path = [] }
    }

    @ViewBuilder
    private var content: some View {
        if trimmedQuery.isEmpty {
            ClipStartView {
                // Asks for the permission if needed, on this tap only.
                location.locate()
                path.append(.nearby)
            }
        } else if let regions {
            if regions.isEmpty {
                ContentUnavailableView.search(text: trimmedQuery)
            } else {
                results(regions)
            }
        } else {
            ProgressView()
                .accessibilityLabel("Suche läuft")
        }
    }

    private func results(_ regions: [ClipRegion]) -> some View {
        List {
            ForEach(regions) { region in
                Section {
                    ForEach(region.stations) { station in
                        NavigationLink(value: ClipRoute.station(station)) {
                            Text(AccessibilityCloudClient.highlightedStationName(station.name, matching: query))
                                .frame(minHeight: 44)
                        }
                        .accessibilityLabel(station.name)
                        .accessibilityIdentifier("clipStation")
                    }
                } header: {
                    if regions.count > 1 {
                        Text(region.region.label)
                            .foregroundStyle(Color.hissiTextSecondary)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
                .hissiRows()
            }
        }
        .hissiList()
    }

    // Debounced: .task(id:) cancels the search of the previous keystroke.
    private func search() async {
        guard !trimmedQuery.isEmpty else {
            regions = nil
            return
        }
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        let found = await ClipCatalog.shared.matches(trimmedQuery)
        guard !Task.isCancelled else { return }
        regions = found
        await announce(count: found.reduce(0) { $0 + $1.stations.count })
    }

    // After a pause, so VoiceOver speaks the keys first and the number once.
    private func announce(count: Int) async {
        try? await Task.sleep(for: .seconds(1))
        guard !Task.isCancelled else { return }
        let message = switch count {
        case 0:  String(localized: "Keine Station gefunden")
        case 1:  String(localized: "1 Station gefunden")
        default: String(localized: "\(count) Stationen gefunden")
        }
        AccessibilityNotification.Announcement(message).post()
    }
}

private struct ClipStartView: View {
    let showNearby: () -> Void

    private var isGerman: Bool { Bundle.main.preferredLocalizations.first == "de" }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    LogoMark()
                        .frame(height: 56)
                        .accessibilityHidden(true)
                    Text("Läuft der Aufzug?")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("Gib oben eine Station ein. Hissi zeigt dir, ob ihre Aufzüge in Betrieb sind.")
                }
                .padding(.vertical, 8)
                Button(action: showNearby) {
                    Label("Stationen in der Nähe anzeigen", systemImage: "location")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("clipNearbyButton")
            }
            .hissiRows()

            ClipAppSection(showsFeatures: true)

            // The licenses require naming the sources, as in "Über Hissi".
            Section {
                Text("Die Aufzugsdaten stammen von accessibility.cloud, einem Projekt des gemeinnützigen Sozialhelden e.V.")
                    .font(.subheadline)
                    .foregroundStyle(Color.hissiTextSecondary)
                link("accessibility.cloud", AttributionLinks.accessibilityCloud)
                link("Sozialhelden e.V.", AttributionLinks.sozialhelden)
                Text("Stationsnamen und -orte stammen von DELFI e.V. über gtfs.de (CC BY 4.0) und von der VBB Verkehrsverbund Berlin-Brandenburg GmbH (CC BY).")
                    .font(.subheadline)
                    .foregroundStyle(Color.hissiTextSecondary)
                link("gtfs.de", AttributionLinks.gtfsDE)
                link("VBB", AttributionLinks.vbb)
                link("Lizenz CC BY 4.0", AttributionLinks.ccBy4)
            } header: {
                // The system's header grey falls short of 4.5:1 on the cream ground.
                Text("Daten")
                    .foregroundStyle(Color.hissiTextSecondary)
                    .accessibilityAddTraits(.isHeader)
            }
            .hissiRows()

            Section {
                Text("Hissi braucht kein Konto und sammelt keine Daten. Dein Standort verlässt das Gerät nicht.")
                    .font(.subheadline)
                    .foregroundStyle(Color.hissiTextSecondary)
                link("Datenschutzerklärung", URL(string: isGerman
                    ? "https://hissi.app/datenschutz/" : "https://hissi.app/en/privacy/")!)
            } header: {
                // The system's header grey falls short of 4.5:1 on the cream ground.
                Text("Datenschutz")
                    .foregroundStyle(Color.hissiTextSecondary)
                    .accessibilityAddTraits(.isHeader)
            }
            .hissiRows()
        }
        .hissiList()
    }

    private func link(_ title: LocalizedStringKey, _ destination: URL) -> some View {
        Link(title, destination: destination)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}
