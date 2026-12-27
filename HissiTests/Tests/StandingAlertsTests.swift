import Foundation
import Testing
@testable import HissiCore

// The rules behind the standing alerts (a11yland/Hissi#40, FR21a), checked
// against the scenario fixture Hissi-Android shares.
@Suite struct StandingAlertsTests {
    private struct Fixture: Decodable {
        struct Scenario: Decodable {
            let name: String
            let checks: [Check]
        }
        struct Check: Decodable {
            let at: String
            let elevators: [Elevator]
            let expect: Expected?
        }
        struct Elevator: Decodable {
            let id: String
            let station: String
            let working: Bool?
        }
        struct Expected: Decodable {
            let kind: String
            let station: String
            let others: Int
        }
        let scenarios: [Scenario]
    }

    private func elevator(_ id: String, station: String, working: Bool?) -> MonitoredElevator {
        MonitoredElevator(
            id: id,
            stationId: id,
            elevatorId: "1",
            stationName: station,
            elevatorDescription: "",
            isWorking: working,
            lastChecked: nil
        )
    }

    private func date(_ string: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: string))
    }

    private func expected(_ expect: Fixture.Expected?) -> StandingAlert? {
        guard let expect else { return nil }
        switch expect.kind {
        case "broke":    return .broke(station: expect.station, others: expect.others)
        case "repaired": return .repaired(station: expect.station, others: expect.others)
        default:         Issue.record("unknown kind \(expect.kind)"); return nil
        }
    }

    // MARK: - Fixture

    @Test func scenariosFollowTheFixture() throws {
        let url = try #require(Bundle.module.url(forResource: "standing_alerts", withExtension: "json", subdirectory: "Fixtures"))
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        #expect(!fixture.scenarios.isEmpty)

        for scenario in fixture.scenarios {
            var baseline: AlertBaseline?
            for check in scenario.checks {
                let current = check.elevators.map {
                    elevator($0.id, station: $0.station, working: $0.working)
                }
                let result = StandingAlerts.evaluate(
                    baseline: baseline,
                    current: current,
                    now: try date(check.at)
                )
                #expect(result.alert == expected(check.expect), "\(scenario.name) at \(check.at)")
                baseline = result.baseline
            }
        }
    }

    // MARK: - Rules

    @Test func theServiceBreakIsQuietAndKeepsTheBaseline() throws {
        let seeded = AlertBaseline(known: ["a"], broken: [])
        let broken = [elevator("a", station: "S", working: false)]
        let night = try date("2026-12-21T04:30:00+01:00")

        let kept = StandingAlerts.evaluate(baseline: seeded, current: broken, now: night)
        #expect(kept.alert == nil)
        #expect(kept.baseline == seeded)

        let none = StandingAlerts.evaluate(baseline: nil, current: broken, now: night)
        #expect(none.alert == nil)
        #expect(none.baseline == nil)
    }

    @Test func aFirstCheckSeedsTheBaselineFromTheCurrentState() throws {
        let result = StandingAlerts.evaluate(
            baseline: nil,
            current: [elevator("a", station: "S", working: true), elevator("b", station: "T", working: false), elevator("c", station: "U", working: nil)],
            now: try date("2026-12-19T12:00:00+01:00")
        )
        #expect(result.alert == nil)
        #expect(result.baseline == AlertBaseline(known: ["a", "b", "c"], broken: ["b"]))
    }

    // The consequence spelled out: a break seen at 04:30 neither alerts nor
    // moves the baseline, so the 05:10 check decides on the pre-break state.
    @Test func aBreakSeenInTheServiceBreakIsAnnouncedOnlyIfStillThereAfterward() throws {
        let seeded = AlertBaseline(known: ["a"], broken: [])
        let night = try date("2026-12-21T04:30:00+01:00")
        let morning = try date("2026-12-21T05:10:00+01:00")

        let atNight = StandingAlerts.evaluate(
            baseline: seeded, current: [elevator("a", station: "S", working: false)], now: night
        )
        #expect(atNight.alert == nil)
        #expect(atNight.baseline == seeded)

        let stillBroken = StandingAlerts.evaluate(
            baseline: atNight.baseline, current: [elevator("a", station: "S", working: false)], now: morning
        )
        #expect(stillBroken.alert == .broke(station: "S", others: 0))
    }

    @Test func badNewsWinsOverGoodNewsAndOnlyOneAlertIsPosted() {
        let baseline = AlertBaseline(known: ["a", "b"], broken: ["a"])
        let result = StandingAlerts.evaluate(
            baseline: baseline,
            current: [elevator("a", station: "S", working: true), elevator("b", station: "T", working: false)],
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
        #expect(result.alert == .broke(station: "T", others: 0))
    }

    @Test func aNewFavoriteNeverAlertsButEntersTheBaseline() {
        let baseline = AlertBaseline(known: ["a"], broken: [])
        let result = StandingAlerts.evaluate(
            baseline: baseline,
            current: [elevator("a", station: "S", working: true), elevator("d", station: "D", working: false)],
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
        #expect(result.alert == nil)
        #expect(result.baseline == AlertBaseline(known: ["a", "d"], broken: ["d"]))
    }

    @Test func aRemovedFavoriteLeavesTheBaseline() {
        let baseline = AlertBaseline(known: ["a", "b"], broken: ["b"])
        let result = StandingAlerts.evaluate(
            baseline: baseline,
            current: [elevator("a", station: "S", working: true)],
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
        #expect(result.alert == nil)
        #expect(result.baseline == AlertBaseline(known: ["a"], broken: []))
    }

    @Test func aRepairThatIsNotAnnouncedLeavesTheBrokenSet() {
        let baseline = AlertBaseline(known: ["a", "b"], broken: ["a"])
        let result = StandingAlerts.evaluate(
            baseline: baseline,
            current: [elevator("a", station: "S", working: true), elevator("b", station: "T", working: false)],
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
        #expect(result.baseline?.broken == ["b"])
    }

    // MARK: - Alert text

    @Test func brokeSpeaksTheStationAndIsTimeSensitive() {
        let alert = StandingAlert.broke(station: "S+U Pankow", others: 0)
        #expect(alert.title == "Aufzug außer Betrieb")
        #expect(alert.body == "S+U Pankow")
        #expect(alert.isTimeSensitive)
    }

    @Test func othersAreCountedInTheBody() {
        let alert = StandingAlert.broke(station: "S+U Pankow", others: 2)
        #expect(alert.body == "S+U Pankow und 2 weitere")
    }

    @Test func repairedIsNotTimeSensitive() {
        let alert = StandingAlert.repaired(station: "S+U Pankow", others: 0)
        #expect(alert.title == "Aufzug läuft wieder")
        #expect(alert.body == "S+U Pankow")
        #expect(!alert.isTimeSensitive)
    }
}
