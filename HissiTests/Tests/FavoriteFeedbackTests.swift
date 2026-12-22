import Foundation
import Testing
@testable import HissiCore

// The favorite toggle's announcement, the focus after a removal (#28) and the
// list row's VoiceOver sentence with the not-updated mark (FR10, #31). The
// package has no string catalog, so the German keys come back verbatim.
@Suite struct FavoriteFeedbackTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func elevator(
        description: String = "Gleis 2/3",
        isWorking: Bool? = false,
        sinceDaysAgo: Double? = 3,
        updatedDaysAgo: Double = 0
    ) -> MonitoredElevator {
        MonitoredElevator(
            id: "1", stationId: "s", elevatorId: "1",
            stationName: "S+U Pankow", elevatorDescription: description,
            isWorking: isWorking,
            lastChecked: nil,
            // isDataStale reads the wall clock, not `now`.
            lastUpdated: Date().addingTimeInterval(-updatedDaysAgo * 86_400),
            statusSince: sinceDaysAgo.map { now.addingTimeInterval(-$0 * 86_400) }
        )
    }

    // MARK: - Announcement

    @Test func removalNamesStationAndElevator() {
        #expect(FavoriteFeedback.message(for: elevator(), added: false) == "S+U Pankow, Gleis 2/3 aus Favoriten entfernt")
    }

    @Test func additionNamesStationAndElevator() {
        #expect(FavoriteFeedback.message(for: elevator(), added: true) == "S+U Pankow, Gleis 2/3 zu Favoriten hinzugefügt")
    }

    @Test func withoutDescriptionTheStationAlone() {
        #expect(FavoriteFeedback.message(for: elevator(description: ""), added: false) == "S+U Pankow aus Favoriten entfernt")
    }

    // MARK: - Focus after removal

    @Test func focusMovesToTheNextRow() {
        #expect(FavoriteFeedback.focusAfterRemoving("b", from: ["a", "b", "c"]) == "c")
    }

    @Test func lastRowHandsFocusUp() {
        #expect(FavoriteFeedback.focusAfterRemoving("c", from: ["a", "b", "c"]) == "b")
    }

    @Test func onlyRowLeavesTheEmptyState() {
        #expect(FavoriteFeedback.focusAfterRemoving("a", from: ["a"]) == nil)
    }

    @Test func unknownRowMovesNothing() {
        #expect(FavoriteFeedback.focusAfterRemoving("x", from: ["a", "b"]) == nil)
    }

    // MARK: - Row sentence

    @Test func rowSentenceWritesUnitsOut() {
        #expect(elevator().spokenRow(now: now) == "S+U Pankow, Gleis 2/3, Außer Betrieb seit 3 Tagen")
    }

    @Test func notUpdatedFollowsTheStatus() {
        #expect(elevator().spokenRow(notUpdated: true, now: now)
            == "S+U Pankow, Gleis 2/3, Außer Betrieb seit 3 Tagen, nicht aktualisiert")
    }

    @Test func workingRowHasNoDuration() {
        #expect(elevator(isWorking: true).spokenRow(notUpdated: true, now: now)
            == "S+U Pankow, Gleis 2/3, In Betrieb, nicht aktualisiert")
    }

    @Test func staleWarningComesLastAndOnlyWhenAsked() {
        let stale = elevator(description: "", sinceDaysAgo: nil, updatedDaysAgo: 30)
        #expect(stale.spokenRow(notUpdated: true, staleWarning: true, now: now)
            == "S+U Pankow, Außer Betrieb, nicht aktualisiert, Status möglicherweise veraltet")
        #expect(stale.spokenRow(now: now) == "S+U Pankow, Außer Betrieb")
    }
}
