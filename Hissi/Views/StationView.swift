import SwiftUI

// A station tapped in "In der Nähe": the row's station with the records it was
// built from, so its elevators show without another lookup.
struct NearbySelection: Identifiable {
    // Per tap, not per station: tapping the same row again starts over.
    let id = UUID()
    let station: NearbyStations.Station
    let records: [String: AccessibilityCloudClient.Equipment]
    let fresh: [String: AccessibilityCloudClient.Equipment]
    // When the list's status request was answered; nil while it is out or
    // after it failed.
    let refreshedAt: Date?

    var group: StationGroup {
        SearchGrouping.station(station, records: records, fresh: fresh)
    }

    var onlyElevator: MonitoredElevator? {
        station.total == 1 ? group.sections.first?.elevators.first : nil
    }
}

// All elevators of one station, grouped by network like in the search
// results, each with its status and favorite star. Tapping one opens its
// detail on the same stack.
struct StationView: View {
    let nearby: NearbySelection
    @ObservedObject var service: ElevatorMonitorService
    @ObservedObject var location: LocationProvider
    // The list's actions, where list and detail stand side by side in
    // landscape (see ElevatorDetailView).
    let listActions: ListActions?

    @State private var group: StationGroup
    @State private var refreshedAt: Date?
    @State private var isRefreshing = false

    init(
        nearby: NearbySelection,
        service: ElevatorMonitorService,
        location: LocationProvider,
        listActions: ListActions?
    ) {
        self.nearby = nearby
        self.service = service
        self.location = location
        self.listActions = listActions
        _group = State(initialValue: nearby.group)
        _refreshedAt = State(initialValue: nearby.refreshedAt)
        // From the first frame on: without an answer, refresh() is about to ask.
        _isRefreshing = State(initialValue: nearby.refreshedAt == nil)
    }

    var body: some View {
        List {
            // The rows are up but their statuses may be the snapshot's.
            if isRefreshing {
                RefreshingNotice()
            }
            Section {
                ForEach(group.sections) { section in
                    if group.sections.count > 1 {
                        NetworkSubheader(network: section.network)
                    }
                    ForEach(section.elevators) { elevator in
                        ElevatorResultRow(
                            row: DetailSelection(elevator: elevator, fromSearch: false),
                            service: service
                        )
                    }
                }
            }
            .hissiRows()
        }
        .hissiList()
        .accessibilityIdentifier("stationView")
        .navigationTitle(nearby.station.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let listActions { listActions }
        }
        .navigationDestination(for: DetailSelection.self) { row in
            ElevatorDetailView(
                elevator: row.elevator,
                service: service,
                location: location,
                onRefreshed: { group = SearchGrouping.replacing(group, id: row.elevator.id, with: $0) },
                listActions: listActions
            )
        }
        .task { await refresh() }
    }

    // One targeted request over the station's elevators — skipped while the
    // list's own answer (or this view's last one) is still current.
    private func refresh() async {
        if let refreshedAt, Date().timeIntervalSince(refreshedAt) < RefreshInterval.cacheReuseSeconds { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let answer = await EquipmentCatalog.shared.equipment(
            for: NearbyStations.elevatorIds(of: [nearby.station])
        )
        guard !Task.isCancelled else { return }
        // A failed request leaves every status unknown, as in the nearby
        // list: nothing here says how old the snapshot's status is.
        let station = NearbyStations.afterRefresh([nearby.station], with: answer)[0]
        withAnimation {
            group = SearchGrouping.station(station, records: nearby.records, fresh: answer)
        }
        refreshedAt = answer.isEmpty ? nil : Date()
    }
}
