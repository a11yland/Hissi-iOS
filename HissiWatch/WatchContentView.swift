import SwiftUI

extension View {
    // A carousel row as a card on the surface colour — a plain Color would
    // fill the row square, the rounded shape keeps the carousel's outline.
    func watchCard() -> some View {
        listRowBackground(RoundedRectangle(cornerRadius: 14).fill(Color.watchSurface))
    }
}

private func statusLabel(_ working: Bool?) -> String {
    ElevatorStatus(isWorking: working).label
}

// Screens the root stack pushes besides an elevator id (String).
enum WatchRoute: Hashable {
    case nearby
}

struct WatchContentView: View {
    @ObservedObject private var sync = WatchSync.shared
    @StateObject private var service = WatchElevatorService()
    @Environment(\.scenePhase) private var scenePhase
    // Type-erased on purpose: the nearby screen pushes its own station
    // values from inside the stack (WatchNearbyView), which a typed path
    // couldn't hold next to the elevator ids.
    @State private var path = NavigationPath()

    private var elevators: [MonitoredElevator] {
        // The push decides which elevators, the newer check their status —
        // otherwise an old push would hide what the watch just fetched.
        guard let received = sync.received else { return service.elevators }
        return ElevatorMirror.adopting(service.elevators, into: received)
    }

    var body: some View {
        NavigationStack(path: $path) {
            // Without favorites the list is just the nearby entry — no
            // "Keine Daten" placeholder: the watch can't tell "none" from
            // "not synced yet", and neither reading is something to act on
            // here (favorites are managed on the phone).
            List {
                // First, above the favorites: reachable without the
                // complication (a face slot is optional, the feature isn't),
                // and where the wrist starts scrolling — the favorites can
                // run long, this entry must not sit under them.
                NavigationLink(value: WatchRoute.nearby) {
                    Label("In der Nähe", systemImage: "location")
                        .font(.caption)
                        .fontWeight(.semibold)
                }
                .accessibilityIdentifier("nearbyEntry")
                .watchCard()

                ForEach(elevators) { elevator in
                    NavigationLink(value: elevator.id) {
                        WatchElevatorRow(elevator: elevator)
                    }
                    .accessibilityIdentifier("elevatorRow.\(ElevatorStatus(isWorking: elevator.isWorking))")
                    .watchCard()
                }

                // One shared poll covers all favorites, so "checked"
                // is shown once instead of per elevator.
                if let checked = elevators.compactMap(\.lastChecked).max() {
                    Text("Geprüft \(MonitoredElevator.relativeTime(since: checked))")
                        .font(.caption2)
                        .foregroundStyle(Color.watchTextSecondary)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.carousel)
            .navigationDestination(for: String.self) { id in
                WatchElevatorPager(elevators: elevators, startId: id)
            }
            .navigationDestination(for: WatchRoute.self) { route in
                switch route {
                case .nearby: WatchNearbyView()
                }
            }
            // The mark instead of a wordmark: watchOS puts the title top-left,
            // where the icon identifies the app just as well and spends no
            // width on letters. VoiceOver still gets the name.
            .navigationTitle {
                LogoMark()
                    .frame(height: 18)
                    .accessibilityLabel(Text(verbatim: "Hissi"))
            }
        }
        .task {
            await service.refresh()
        }
        // `.task` runs once per launch; the app often stays in memory for
        // hours, and coming back to it has to check again.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await service.refresh() }
        }
        // The nearby complication's tap lands here (cold start included):
        // replace whatever is pushed, the user asked for one screen.
        .onOpenURL { url in
            guard let link = AppDeepLink(url) else { return }
            switch link {
            // The web link never reaches the watch; it has no search.
            case .favorites, .search: path = NavigationPath()
            case .nearby: path = NavigationPath([WatchRoute.nearby])
            }
        }
    }
}

struct WatchElevatorPager: View {
    let elevators: [MonitoredElevator]
    @State private var selection: String

    init(elevators: [MonitoredElevator], startId: String) {
        self.elevators = elevators
        _selection = State(initialValue: startId)
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(elevators) { elevator in
                WatchElevatorDetailView(elevator: elevator)
                    .tag(elevator.id)
            }
        }
        .tabViewStyle(.verticalPage)
    }
}

struct WatchElevatorDetailView: View {
    let elevator: MonitoredElevator

    var body: some View {
        let status = ElevatorStatus(isWorking: elevator.isWorking)
        // Scrollable and without line limits: at the larger watch text sizes
        // a page outgrows the screen, and a clipped disruption reason could
        // not be read anywhere else. Inside the `.verticalPage` pager the
        // page scrolls to its end before the crown moves on to the next one.
        ScrollView {
            VStack(spacing: 6) {
                Image(systemName: status.symbolName)
                    .font(.title3)
                    .foregroundStyle(status.watchSymbolColor)
                    .accessibilityHidden(true)

                Text(elevator.stationName)
                    .font(.headline)
                    .multilineTextAlignment(.center)

                if !elevator.elevatorDescription.isEmpty {
                    Text(elevator.elevatorDescription)
                        .font(.caption2)
                        .foregroundStyle(Color.watchTextSecondary)
                        .multilineTextAlignment(.center)
                }

                Text(statusLabel(elevator.isWorking))
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(status.watchTextColor)

                if let stateExplanation = elevator.stateExplanation, !stateExplanation.isEmpty {
                    Text(stateExplanation)
                        .font(.caption2)
                        .foregroundStyle(Color.watchTextSecondary)
                        .multilineTextAlignment(.center)
                }

                Text(elevator.lastUpdatedLabel)
                    .font(.caption2)
                    .foregroundStyle(Color.watchTextSecondary)

                if elevator.isDataStale {
                    Label("Evtl. veraltet", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(Color.watchStatusAmber)
                }

                if !elevator.sourceName.isEmpty || !elevator.organizationName.isEmpty {
                    VStack(spacing: 1) {
                        if !elevator.sourceName.isEmpty { Text(elevator.sourceName) }
                        if !elevator.organizationName.isEmpty { Text(elevator.organizationName) }
                    }
                    .font(.caption2)
                    .foregroundStyle(Color.watchTextSecondary)
                    .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 8)
        }
    }
}

struct WatchElevatorRow: View {
    let elevator: MonitoredElevator

    var body: some View {
        let status = ElevatorStatus(isWorking: elevator.isWorking)
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: status.symbolName)
                .font(.caption)
                .foregroundStyle(status.watchSymbolColor)
                .padding(.top, 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(elevator.stationName)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .lineLimit(2)

                if !elevator.elevatorDescription.isEmpty {
                    Text(elevator.elevatorDescription)
                        .font(.caption2)
                        .foregroundStyle(Color.watchTextSecondary)
                        .lineLimit(2)
                }

                Text(statusLabel(elevator.isWorking))
                    .font(.caption2)
                    .fontWeight(.medium)
                    .foregroundStyle(status.watchTextColor)
            }
        }
        .padding(.vertical, 2)
    }
}
