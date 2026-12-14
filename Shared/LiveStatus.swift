import Foundation

// The "Live-Status": one running report over all favorites that the user starts
// for a trip and that speaks up on its own — as a Live Activity on the Lock
// Screen and in the Dynamic Island. It is what the passive surfaces (widget,
// complications) cannot do: alert when something changes while the phone is in
// a pocket.
//
// Everything in this file is pure Foundation — no ActivityKit — so the rules
// stay unit-testable in the SwiftPM package (which builds on macOS) and the
// ActivityKit side stays a thin shell (Shared/LiveStatusAttributes.swift).
//
// nonisolated throughout: pure value types built from nonisolated contexts
// (widget extension, background task) while the targets default actor isolation
// to MainActor.

// MARK: - Mode

// How a live status ends — chosen when the user starts it, fixed for its
// lifetime (it is part of the Live Activity’s static attributes).
nonisolated enum LiveStatusMode: Codable, Hashable {
    // "Für die Fahrt": runs until a fixed end time.
    case trip(endsAt: Date)
    // "Bis alles wieder läuft": runs until no favorite is broken any more.
    case untilRepaired

    // Two hours cover a cross-town trip with changes and stay well inside the
    // few hours iOS grants a Live Activity before ending it itself.
    static let tripDuration: TimeInterval = 2 * 60 * 60

    var endsAt: Date? {
        switch self {
        case .trip(let date): date
        case .untilRepaired:  nil
        }
    }

    var label: String {
        switch self {
        case .trip:          String(localized: "Fahrt")
        case .untilRepaired: String(localized: "Bis alles wieder läuft")
        }
    }
}

// MARK: - State

// What the Live Activity draws — the ContentState, re-encoded on every update.
// Deliberately not `[MonitoredElevator]`: the payload is capped at 4 KB and the
// surfaces need a handful of fields, not the full records.
nonisolated struct LiveStatusState: Codable, Hashable {
    struct Row: Codable, Hashable, Identifiable {
        let id: String
        let stationName: String
        let elevatorDescription: String
        let isWorking: Bool?
        // Since when the status holds ("seit 3 Tagen"); optional, so a state
        // encoded before the field existed — a running activity across an
        // app update — still decodes.
        var statusSince: Date? = nil

        var status: ElevatorStatus { ElevatorStatus(isWorking: isWorking) }
    }

    // The rows are the elevators that are *not* working — broken first, then
    // unknown; a working elevator is no news, so an all-clear carries none
    // and the header is the whole message. The Lock Screen fits three rows,
    // the expanded Dynamic Island four — beyond that the counts in the
    // header do the talking.
    static let maxRows = 4

    let verdict: ElevatorSummary.Verdict
    let brokenCount: Int
    let unknownCount: Int
    let total: Int
    let affectedStations: [String]
    let rows: [Row]
    // Poll time (MonitoredElevator.lastChecked semantics): when the app last
    // asked — not how fresh the data is at the source. It drives the staleDate
    // the activity marks itself with.
    //
    // Taken from the elevators themselves rather than from "now": a state built
    // when nothing was polled (a favorite toggle, a failed refresh) must not
    // claim a fresh check. Explicit only in tests.
    let checkedAt: Date

    init(_ elevators: [MonitoredElevator], checkedAt: Date? = nil) {
        let summary = ElevatorSummary(elevators)
        verdict = summary.verdict
        brokenCount = summary.brokenCount
        unknownCount = summary.unknownCount
        total = summary.total
        affectedStations = summary.affectedStations
        rows = ElevatorRanking.byUrgency(elevators)
            .filter { $0.isWorking != true }
            .prefix(Self.maxRows)
            .map {
                Row(
                    id: $0.id,
                    stationName: $0.stationName,
                    elevatorDescription: $0.elevatorDescription,
                    isWorking: $0.isWorking,
                    statusSince: $0.statusSince
                )
            }
        self.checkedAt = checkedAt ?? elevators.compactMap(\.lastChecked).max() ?? Date()
    }

    // The aggregate verdict, rebuilt from the stored counts: the Live Activity
    // carries no elevators, and still has to say exactly what the widget and
    // the complications say (FR13).
    var summary: ElevatorSummary {
        ElevatorSummary(
            verdict: verdict,
            brokenCount: brokenCount,
            unknownCount: unknownCount,
            total: total,
            affectedStations: affectedStations
        )
    }

    // Elevators not working — what the rows list, before the cap.
    var affectedCount: Int { brokenCount + unknownCount }

    // Affected favorites beyond the row cap — the "+ n weitere" line.
    var hiddenRowCount: Int { max(0, affectedCount - rows.count) }
}

// MARK: - Alerts

// A status change worth interrupting for. Without a push server this is the
// app's only way to warn actively, so it has to be rare enough to stay
// credible: only real transitions, never a re-announcement of a standing
// disruption on every refresh.
nonisolated enum LiveStatusAlert: Equatable {
    case broke(station: String, count: Int)
    case repaired(station: String)

    // Compared per elevator id, not by counts: one elevator breaking while
    // another is repaired leaves the counts identical and still deserves an
    // alert. Computed from the full favorites rather than the capped rows, so a
    // defect outside the displayed rows is not missed.
    //
    // Only elevators the live status already knew about count — one favorited
    // mid-trip that arrives broken is a fact, not an event it witnessed.
    static func transition(
        from previous: [MonitoredElevator]?,
        to current: [MonitoredElevator]
    ) -> LiveStatusAlert? {
        guard let previous, !previous.isEmpty else { return nil }
        let known = Set(previous.map(\.id))
        let brokenBefore = Set(previous.filter { $0.isWorking == false }.map(\.id))

        // Bad news outranks good news, same precedence as the verdict itself.
        let newlyBroken = current.filter {
            $0.isWorking == false && known.contains($0.id) && !brokenBefore.contains($0.id)
        }
        if let first = newlyBroken.first {
            return .broke(station: first.stationName, count: newlyBroken.count)
        }

        let repaired = current.filter { $0.isWorking == true && brokenBefore.contains($0.id) }
        if let first = repaired.first {
            return .repaired(station: first.stationName)
        }
        return nil
    }

    var title: String {
        switch self {
        case .broke:    String(localized: "Aufzug außer Betrieb")
        case .repaired: String(localized: "Aufzug wieder in Betrieb")
        }
    }

    var body: String {
        switch self {
        case .broke(let station, let count):
            count > 1 ? String(localized: "\(station) und \(count - 1) weitere") : station
        case .repaired(let station):
            station
        }
    }
}

// MARK: - Rules

nonisolated enum LiveStatusRules {
    // Why a live status stops: its time is up, the news is good again, or there
    // is nothing left to report on — an activity over an empty favorites list
    // would sit on the Lock Screen saying nothing.
    static func shouldEnd(mode: LiveStatusMode, state: LiveStatusState, now: Date) -> Bool {
        if state.verdict == .noFavorites { return true }
        switch mode {
        case .trip(let endsAt): return now >= endsAt
        case .untilRepaired:    return state.verdict == .allWorking
        }
    }

    // When an update counts as overdue: two live-status cycles after the last
    // poll. Past it the activity no longer presents its status as current.
    static func overdueDate(checkedAt: Date) -> Date {
        checkedAt.addingTimeInterval(RefreshInterval.liveStatusSeconds * 2)
    }

    // The staleDate every update carries — the one moment ActivityKit redraws
    // an activity on its own, without the app. Whichever comes first: the
    // update being overdue, or a trip's end time. The end needs no push and no
    // running app to *show*; only removing the activity needs the app
    // (endIfDue at its next run), so the redraw at the end time is what keeps
    // an expired live status from looking live in the meantime.
    static func staleDate(mode: LiveStatusMode, state: LiveStatusState) -> Date {
        let overdue = overdueDate(checkedAt: state.checkedAt)
        guard let endsAt = mode.endsAt else { return overdue }
        return min(overdue, endsAt)
    }

    // What the activity shows at render time. `isStale` is ActivityKit's flag
    // for "staleDate has passed": when the end time was the earlier of the two
    // candidates it is the end that made the activity stale, so the ended
    // state needs no clock in the view. `now` catches the remaining case — a
    // redraw after the end that followed an earlier overdue marker.
    static func phase(
        mode: LiveStatusMode,
        state: LiveStatusState,
        isStale: Bool,
        now: Date
    ) -> LiveStatusPhase {
        if shouldEnd(mode: mode, state: state, now: now) { return .ended }
        guard isStale else { return .live }
        if let endsAt = mode.endsAt, endsAt <= overdueDate(checkedAt: state.checkedAt) {
            return .ended
        }
        return .outdated
    }

    // How soon the background task should run next. While a trip runs it asks
    // for its end time if that comes before the regular cadence, so the
    // activity is removed close to its end rather than up to a cycle late.
    // earliestBeginDate stays a hint — the system decides when it really runs.
    static func backgroundRefreshDelay(running: Bool, endsAt: Date?, now: Date) -> TimeInterval {
        let regular = RefreshInterval.interval(liveStatusRunning: running)
        guard running, let endsAt else { return regular }
        return min(regular, max(0, endsAt.timeIntervalSince(now)))
    }
}

// MARK: - Phase

// Where a running live status stands, as drawn on every surface (Lock Screen,
// every Dynamic Island region, watch). Without a push server an update can be
// late and the end can pass before the app gets to end the activity — both
// are said out loud, never shown as a live, current status (FR21, FR21b).
nonisolated enum LiveStatusPhase: Equatable {
    case live
    // An update is overdue: the status shown may no longer hold.
    case outdated
    // The end time has passed (or the end rule holds) — the activity only
    // waits for the app to remove it.
    case ended

    // The marker in words — on screen next to a symbol, and part of the
    // VoiceOver sentence, never colour alone.
    var marker: String? {
        switch self {
        case .live:     nil
        case .outdated: String(localized: "Status möglicherweise veraltet")
        case .ended:    String(localized: "Live-Status beendet")
        }
    }

    // The symbol that carries the marker where there is no room for words
    // (minimal, compact).
    var markerSymbol: String? {
        switch self {
        case .live:     nil
        case .outdated: "exclamationmark.triangle.fill"
        case .ended:    "flag.checkered"
        }
    }

    // A status sentence with the marker appended, so VoiceOver hears it in
    // the same breath as the status it qualifies.
    func spoken(_ sentence: String) -> String {
        guard let marker else { return sentence }
        return "\(sentence), \(marker)"
    }
}

// MARK: - Cadence hint

// Whether a live status is running, mirrored into the App Group so nonisolated
// callers (the background-task scheduler) can pick the refresh cadence without
// reaching into ActivityKit or the main actor. ActivityKit stays the source of
// truth; this is a hint, and a stale `true` costs nothing but one earlier
// background-refresh request.
nonisolated enum LiveStatusFlag {
    private static let key = "liveStatusRunning"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: ElevatorCache.appGroupID) ?? .standard
    }

    static var isRunning: Bool {
        get { defaults.bool(forKey: key) }
        set { defaults.set(newValue, forKey: key) }
    }

    // A running trip's end time, so the scheduler can ask to run at the end
    // (LiveStatusRules.backgroundRefreshDelay). Nil for untilRepaired.
    static var endsAt: Date? {
        get { defaults.object(forKey: endsAtKey) as? Date }
        set { defaults.set(newValue, forKey: endsAtKey) }
    }
    private static let endsAtKey = "liveStatusEndsAt"
}
