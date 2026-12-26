import Foundation

// What the app says when a favorite is added or removed (WCAG 4.1.3): the
// star only swaps its label and a removed row just disappears, so without
// this the change goes unconfirmed. Hissi-Android speaks the same sentences.
// Pure and unit-tested; the app posts the message as a VoiceOver
// announcement.
nonisolated enum FavoriteFeedback {
    // Station and elevator: a station often has several favorited lifts, and
    // "S+U Pankow aus Favoriten entfernt" wouldn't say which one went.
    static func subject(for elevator: MonitoredElevator) -> String {
        elevator.elevatorDescription.isEmpty
            ? elevator.stationName
            : "\(elevator.stationName), \(elevator.elevatorDescription)"
    }

    static func message(for elevator: MonitoredElevator, added: Bool) -> String {
        let name = subject(for: elevator)
        return added
            ? String(localized: "\(name) zu Favoriten hinzugefügt")
            : String(localized: "\(name) aus Favoriten entfernt")
    }

    // Where VoiceOver focus goes once a row is removed from the list: the
    // row that moves up into its place, the one above when it was the last,
    // nil when the list is empty then (the empty state takes the focus).
    static func focusAfterRemoving(_ id: String, from ids: [String]) -> String? {
        guard let index = ids.firstIndex(of: id) else { return nil }
        if index + 1 < ids.count { return ids[index + 1] }
        return index > 0 ? ids[index - 1] : nil
    }
}

extension MonitoredElevator {
    // A list row as one VoiceOver sentence: "S+U Pankow, Gleis 2/3, Außer
    // Betrieb seit 3 Tagen, nicht aktualisiert" — the app's list rows and
    // the widgets' rows. `notUpdated` marks a favorite the last refresh
    // could not reach (FR10), `staleWarning` adds the possibly-outdated-data
    // flag where the row shows it.
    nonisolated func spokenRow(
        notUpdated: Bool = false,
        staleWarning: Bool = false,
        now: Date = Date()
    ) -> String {
        [
            stationName,
            elevatorDescription.isEmpty ? nil : elevatorDescription,
            ElevatorStatus(isWorking: isWorking).sentence(since: shownStatusSince, now: now),
            notUpdated ? String(localized: "nicht aktualisiert") : nil,
            staleWarning && isDataStale ? String(localized: "Status möglicherweise veraltet") : nil,
        ]
        .compactMap { $0 }
        .joined(separator: ", ")
    }
}
