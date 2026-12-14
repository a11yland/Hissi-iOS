import Foundation

// What the favorites list says while a refresh could not reach some or all
// favorites: they keep the status they showed (EquipmentCatalog.equipment
// answers a failed request for no one), so the notice names how many are
// affected and how old their status is — rather than a bare "something
// failed". Pure and unit-tested; the app draws it as a fixed line under the
// "Favoriten" headline.
// nonisolated: built from the service's state, read from views — the targets
// default to MainActor isolation, the test package doesn't.
nonisolated struct RefreshFailureNotice: Equatable {
    let failedCount: Int
    let totalCount: Int
    // The oldest poll time among the failed favorites — the age of the
    // oldest status still on screen. nil when none of them ever had one.
    let lastChecked: Date?

    // nil when nothing failed (or the failed favorites are gone meanwhile).
    init?(elevators: [MonitoredElevator], failedIds: Set<String>) {
        let failed = elevators.filter { failedIds.contains($0.id) }
        guard !failed.isEmpty else { return nil }
        failedCount = failed.count
        totalCount = elevators.count
        lastChecked = failed.compactMap(\.lastChecked).min()
    }

    var title: String {
        if failedCount == totalCount { return String(localized: "Aktualisierung fehlgeschlagen") }
        return failedCount == 1
            ? String(localized: "1 Aufzug nicht aktualisiert")
            : String(localized: "\(failedCount) Aufzüge nicht aktualisiert")
    }

    // "Letzter Stand: vor 2 Std." — `spoken` writes the units out.
    func detail(now: Date = Date(), spoken: Bool = false) -> String {
        guard let lastChecked else { return String(localized: "Noch kein Status bekannt.") }
        return String(localized: "Letzter Stand: \(MonitoredElevator.relativeTime(since: lastChecked, now: now, spoken: spoken))")
    }

    // The notice as one VoiceOver sentence.
    func spokenMessage(now: Date = Date()) -> String {
        "\(title). \(detail(now: now, spoken: true))"
    }

    // Whether this refresh should announce the notice: when it appears, and
    // after every refresh the user asked for (the pull needs an answer).
    // A routine poll that fails again while the notice stands stays silent —
    // offline, that would otherwise repeat every 30 minutes and on every
    // return to the app.
    static func shouldAnnounce(_ notice: RefreshFailureNotice?, wasShown: Bool, requestedByUser: Bool) -> Bool {
        notice != nil && (!wasShown || requestedByUser)
    }
}
