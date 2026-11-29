import Foundation
import Testing
@testable import HissiCore

// FR14a: a status without a successful check for four refresh intervals is
// presented as unknown on the glanceable surfaces.
@Suite struct StatusExpiryTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let limit = RefreshInterval.statusExpirySeconds

    private func elevator(
        _ name: String,
        _ isWorking: Bool?,
        checkedAgo seconds: TimeInterval?
    ) -> MonitoredElevator {
        MonitoredElevator(
            id: name,
            stationId: name,
            elevatorId: name,
            stationName: name,
            elevatorDescription: "",
            isWorking: isWorking,
            lastChecked: seconds.map { now.addingTimeInterval(-$0) },
            statusSince: isWorking == false ? now.addingTimeInterval(-86_400) : nil,
            stateExplanation: isWorking == false ? "Außer Betrieb" : nil
        )
    }

    @Test func limitIsFourRefreshIntervals() {
        #expect(limit == 4 * RefreshInterval.seconds)
        #expect(limit == 2 * 60 * 60)
    }

    @Test func freshStatusStays() {
        let fresh = elevator("A", true, checkedAgo: limit - 1)
        #expect(!StatusExpiry.isExpired(fresh, asOf: now))
        #expect(StatusExpiry.apply([fresh], asOf: now) == [fresh])
    }

    // An old all-clear is the case the rule exists for.
    @Test func oldAllClearBecomesUnknown() {
        let old = [elevator("A", true, checkedAgo: limit), elevator("B", true, checkedAgo: limit + 3600)]
        #expect(ElevatorSummary(old).verdict == .allWorking)
        #expect(ElevatorSummary(StatusExpiry.apply(old, asOf: now)).verdict == .unknown)
    }

    // An old disruption is just as unconfirmed — and its reason and "seit …"
    // go with it, they only describe the status.
    @Test func oldDisruptionBecomesUnknownAndLosesItsDescription() throws {
        let expired = try #require(StatusExpiry.apply([elevator("A", false, checkedAgo: limit)], asOf: now).first)
        #expect(expired.isWorking == nil)
        #expect(expired.stateExplanation == nil)
        #expect(expired.statusSince == nil)
        #expect(expired.lastChecked == now.addingTimeInterval(-limit))
    }

    // Each elevator answers for its own check: a partly failed refresh must
    // not drag the freshly confirmed disruption down to unknown.
    @Test func expiresPerElevator() {
        let mixed = [elevator("A", false, checkedAgo: 60), elevator("B", true, checkedAgo: limit + 60)]
        let summary = ElevatorSummary(StatusExpiry.apply(mixed, asOf: now))
        #expect(summary.verdict == .broken)
        #expect(summary.brokenCount == 1)
        #expect(summary.unknownCount == 1)
    }

    @Test func unknownAndUncheckedAreLeftAlone() {
        let unknown = elevator("A", nil, checkedAgo: limit * 10)
        let unchecked = elevator("B", true, checkedAgo: nil)
        #expect(!StatusExpiry.isExpired(unknown, asOf: now))
        #expect(!StatusExpiry.isExpired(unchecked, asOf: now))
        #expect(StatusExpiry.apply([unknown, unchecked], asOf: now) == [unknown, unchecked])
    }

    // A check time ahead of the clock (clock change) is not old.
    @Test func checkInTheFutureIsNotExpired() {
        #expect(!StatusExpiry.isExpired(elevator("A", true, checkedAgo: -600), asOf: now))
    }

    @Test func timelineGetsAnEntryPerUpcomingExpiry() {
        let elevators = [
            elevator("A", true, checkedAgo: 0),
            elevator("B", false, checkedAgo: 0),
            elevator("C", true, checkedAgo: 1800),
            elevator("D", true, checkedAgo: limit + 60),   // already expired
            elevator("E", nil, checkedAgo: 0),             // nothing to expire
            elevator("F", true, checkedAgo: nil),
        ]
        #expect(StatusExpiry.timelineDates(elevators, from: now) == [
            now,
            now.addingTimeInterval(limit - 1800),
            now.addingTimeInterval(limit),
        ])
    }

    // The scheduled entry is the one that flips: fresh now, unknown then.
    @Test func scheduledEntryShowsTheExpiredVerdict() throws {
        let elevators = [elevator("A", true, checkedAgo: 0)]
        let dates = StatusExpiry.timelineDates(elevators, from: now)
        #expect(dates.count == 2)
        let verdicts = dates.map { ElevatorSummary(StatusExpiry.apply(elevators, asOf: $0)).verdict }
        #expect(verdicts == [.allWorking, .unknown])
    }

    @Test func nothingToScheduleWithoutAKnownStatus() {
        #expect(StatusExpiry.timelineDates([], from: now) == [now])
        #expect(StatusExpiry.timelineDates([elevator("A", nil, checkedAgo: 0)], from: now) == [now])
    }
}
