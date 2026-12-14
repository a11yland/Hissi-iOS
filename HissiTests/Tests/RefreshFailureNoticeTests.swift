import Foundation
import Testing
@testable import HissiCore

// The line the favorites list shows while a refresh couldn't reach some
// favorites. The package has no string catalog, so the German keys come back
// verbatim.
@Suite struct RefreshFailureNoticeTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func elevator(_ id: String, checkedMinutesAgo: Int?) -> MonitoredElevator {
        MonitoredElevator(
            id: id, stationId: id, elevatorId: "1",
            stationName: id, elevatorDescription: "",
            isWorking: true,
            lastChecked: checkedMinutesAgo.map { now.addingTimeInterval(-Double($0) * 60) }
        )
    }

    @Test func nothingFailedShowsNothing() {
        #expect(RefreshFailureNotice(elevators: [elevator("a", checkedMinutesAgo: 5)], failedIds: []) == nil)
    }

    // A favorite removed meanwhile no longer counts.
    @Test func failedIdsOfRemovedFavoritesShowNothing() {
        #expect(RefreshFailureNotice(elevators: [elevator("a", checkedMinutesAgo: 5)], failedIds: ["gone"]) == nil)
    }

    @Test func allFailedNamesTheOldestStatus() throws {
        let notice = try #require(RefreshFailureNotice(
            elevators: [elevator("a", checkedMinutesAgo: 30), elevator("b", checkedMinutesAgo: 150)],
            failedIds: ["a", "b"]
        ))
        #expect(notice.title == "Aktualisierung fehlgeschlagen")
        #expect(notice.detail(now: now) == "Letzter Stand: vor 2 Std.")
        #expect(notice.spokenMessage(now: now) == "Aktualisierung fehlgeschlagen. Letzter Stand: vor 2 Stunden")
    }

    @Test func partialFailureCountsTheAffected() throws {
        let elevators = [elevator("a", checkedMinutesAgo: 30), elevator("b", checkedMinutesAgo: 30), elevator("c", checkedMinutesAgo: 30)]
        let one = try #require(RefreshFailureNotice(elevators: elevators, failedIds: ["a"]))
        #expect(one.title == "1 Aufzug nicht aktualisiert")
        let two = try #require(RefreshFailureNotice(elevators: elevators, failedIds: ["a", "b"]))
        #expect(two.title == "2 Aufzüge nicht aktualisiert")
    }

    @Test func neverCheckedSaysSo() throws {
        let notice = try #require(RefreshFailureNotice(elevators: [elevator("a", checkedMinutesAgo: nil)], failedIds: ["a"]))
        #expect(notice.detail(now: now) == "Noch kein Status bekannt.")
    }

    // Announced when it appears and whenever the user asked; a routine poll
    // that fails again stays silent.
    @Test func announcementRules() throws {
        let notice = try #require(RefreshFailureNotice(elevators: [elevator("a", checkedMinutesAgo: 5)], failedIds: ["a"]))
        #expect(RefreshFailureNotice.shouldAnnounce(notice, wasShown: false, requestedByUser: false))
        #expect(RefreshFailureNotice.shouldAnnounce(notice, wasShown: true, requestedByUser: true))
        #expect(!RefreshFailureNotice.shouldAnnounce(notice, wasShown: true, requestedByUser: false))
        #expect(!RefreshFailureNotice.shouldAnnounce(nil, wasShown: true, requestedByUser: true))
    }
}
