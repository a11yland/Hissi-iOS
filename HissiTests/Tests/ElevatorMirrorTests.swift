import Foundation
import Testing
@testable import HissiCore

// The watch's mirror: the phone's push decides which elevators, the newer
// check decides their status.
@Suite struct ElevatorMirrorTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func elevator(
        _ id: String,
        _ isWorking: Bool?,
        checkedAgo seconds: TimeInterval?,
        index: Int = 0,
        addedAt: Date? = nil
    ) -> MonitoredElevator {
        MonitoredElevator(
            id: id,
            stationId: id,
            elevatorId: id,
            elevatorIndex: index,
            stationName: "Station \(id)",
            elevatorDescription: "",
            isWorking: isWorking,
            lastChecked: seconds.map { now.addingTimeInterval(-$0) },
            statusSince: isWorking == false ? now.addingTimeInterval(-86_400) : nil,
            stateExplanation: isWorking == false ? "Außer Betrieb" : nil,
            addedAt: addedAt
        )
    }

    // The reported bug: the complication had already found a disruption, but
    // the replayed all-clear kept the watch app's list on the old status.
    @Test func replayedPushDoesNotHideANewDisruption() {
        let push = [elevator("1", true, checkedAgo: 3 * 3600), elevator("2", true, checkedAgo: 3 * 3600)]
        let stored = [elevator("1", false, checkedAgo: 600), elevator("2", true, checkedAgo: 600)]
        #expect(ElevatorMirror.adopting(stored, into: push) == stored)
    }

    // The other direction: an old disruption that has since been repaired.
    @Test func replayedPushDoesNotBringBackAnOldDisruption() throws {
        let push = [elevator("1", false, checkedAgo: 3 * 3600), elevator("2", true, checkedAgo: 3 * 3600)]
        let stored = [elevator("1", true, checkedAgo: 600), elevator("2", true, checkedAgo: 600)]
        let merged = ElevatorMirror.adopting(stored, into: push)
        #expect(ElevatorSummary(push).verdict == .broken)
        #expect(ElevatorSummary(merged).verdict == .allWorking)
        let first = try #require(merged.first)
        #expect(first.stateExplanation == nil)
        #expect(first.statusSince == nil)
    }

    @Test func newerPushWins() {
        let push = [elevator("1", false, checkedAgo: 10)]
        let stored = [elevator("1", true, checkedAgo: 600)]
        #expect(ElevatorMirror.adopting(stored, into: push) == push)
    }

    @Test func pushDecidesMembershipOrderAndPlacement() {
        let added = now.addingTimeInterval(-50)
        let push = [
            elevator("3", nil, checkedAgo: nil),
            elevator("1", true, checkedAgo: 900, index: 4, addedAt: added),
        ]
        let stored = [elevator("1", true, checkedAgo: 60), elevator("2", false, checkedAgo: 60)]
        let merged = ElevatorMirror.adopting(stored, into: push)
        #expect(merged.map(\.id) == ["3", "1"])
        #expect(merged[1].lastChecked == now.addingTimeInterval(-60))
        #expect(merged[1].elevatorIndex == 4)
        #expect(merged[1].addedAt == added)
    }

    @Test func checkedStatusBeatsOneNeverChecked() {
        let merged = ElevatorMirror.adopting(
            [elevator("1", true, checkedAgo: 60)], into: [elevator("1", nil, checkedAgo: nil)]
        )
        #expect(merged.first?.isWorking == true)
    }

    // The phone removed a broken favorite while the watch's request was out.
    @Test func refreshDoesNotBringBackARemovedFavorite() {
        let requested = [elevator("1", false, checkedAgo: 3600), elevator("2", true, checkedAgo: 3600)]
        let refreshed = [elevator("1", false, checkedAgo: 0), elevator("2", true, checkedAgo: 0)]
        let current = [elevator("2", true, checkedAgo: 5)]
        let merged = ElevatorMirror.adopting(refreshed: refreshed, of: requested, into: current)
        #expect(merged == [refreshed[1]])
    }

    // A seed-id favorite comes back under its live id.
    @Test func refreshAdoptsTheLiveIdentity() {
        let requested = [elevator("seed-1", nil, checkedAgo: nil)]
        let refreshed = [elevator("4711", true, checkedAgo: 0)]
        #expect(
            ElevatorMirror.adopting(refreshed: refreshed, of: requested, into: requested) == refreshed
        )
    }

    // A failed refresh hands back the old values: nothing changes.
    @Test func failedRefreshChangesNothing() {
        let list = [elevator("1", true, checkedAgo: 3600)]
        #expect(ElevatorMirror.adopting(refreshed: list, of: list, into: list) == list)
    }
}
