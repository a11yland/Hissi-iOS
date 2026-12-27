import Foundation
import Testing
@testable import HissiCore

// The one definition of the service break (FR21a, FR27), checked against the
// fixture Hissi-Android shares.
@Suite struct ServiceBreakTests {
    private struct Fixture: Decodable {
        struct Moment: Decodable {
            let name: String
            let date: String
            let expected: Bool
        }
        struct Period: Decodable {
            let name: String
            let start: String
            let end: String
            let expected: Bool
        }
        let contains: [Moment]
        let covers: [Period]
    }

    private func fixture() throws -> Fixture {
        let url = try #require(Bundle.module.url(forResource: "service_break", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    private func date(_ string: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: string))
    }

    @Test func containsFollowsTheFixture() throws {
        let cases = try fixture().contains
        #expect(!cases.isEmpty)
        for moment in cases {
            #expect(ServiceBreak.contains(try date(moment.date)) == moment.expected, "\(moment.name)")
        }
    }

    @Test func coversFollowsTheFixture() throws {
        let cases = try fixture().covers
        #expect(!cases.isEmpty)
        for period in cases {
            #expect(
                ServiceBreak.covers(from: try date(period.start), to: try date(period.end)) == period.expected,
                "\(period.name)"
            )
        }
    }

    @Test func intervalIsFiveHoursFromMidnightInBerlin() throws {
        let night = try #require(ServiceBreak.interval(containing: try date("2026-12-22T02:00:00+01:00")))
        #expect(night.start == (try date("2026-12-22T00:00:00+01:00")))
        #expect(night.end == (try date("2026-12-22T05:00:00+01:00")))
    }

    @Test func aPeriodThatEndsBeforeItStartsIsNotCovered() throws {
        #expect(!ServiceBreak.covers(from: try date("2026-12-21T03:00:00+01:00"), to: try date("2026-12-21T02:00:00+01:00")))
    }
}
