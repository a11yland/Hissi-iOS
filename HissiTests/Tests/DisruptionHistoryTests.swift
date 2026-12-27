import Foundation
import Testing
@testable import HissiCore

// The disruption history (FR27, a11yland/Hissi#39): the rules against the
// shared fixture Hissi-Android copies, the texts, the response parsing and
// the cache.
@Suite struct DisruptionHistoryTests {
    private struct Fixture: Decodable {
        let cases: [Case]
    }

    private struct Case: Decodable {
        let name: String
        let now: String
        // The elevator's current status; absent when the case does not say.
        let isWorking: Bool?
        let spans: [SpanCase]
        let expected: ExpectedCase
    }

    private struct SpanCase: Decodable {
        let status: String
        let start: String
        let end: String?
    }

    private struct ExpectedCase: Decodable {
        let shown: String
        let count: Int
        let totalSeconds: Double
        let disruptions: [DisruptionCase]
    }

    private struct DisruptionCase: Decodable {
        let start: String
        let end: String?
    }

    private func date(_ string: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: string))
    }

    private func fixture() throws -> Fixture {
        let url = try #require(Bundle.module.url(forResource: "disruption_history", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    private func spans(_ cases: [SpanCase]) throws -> [DisruptionHistory.Span] {
        try cases.map { span in
            DisruptionHistory.Span(
                status: span.status == "unknown" ? .unknown : .outOfService,
                start: try date(span.start),
                end: try span.end.map { try date($0) }
            )
        }
    }

    private func expected(_ expectedCase: ExpectedCase) throws -> DisruptionHistory.Display {
        switch expectedCase.shown {
        case "nothing": return .nothing
        case "clear": return .clear
        default:
            let disruptions = try expectedCase.disruptions.map { disruption in
                DisruptionHistory.Disruption(start: try date(disruption.start), end: try disruption.end.map { try date($0) })
            }
            return .disruptions(DisruptionHistory.Summary(disruptions: disruptions, total: expectedCase.totalSeconds))
        }
    }

    @Test func evaluatesTheFixture() throws {
        let cases = try fixture().cases
        #expect(!cases.isEmpty)
        for testCase in cases {
            let result = DisruptionHistory.evaluate(
                try spans(testCase.spans),
                isWorking: testCase.isWorking,
                now: try date(testCase.now)
            )
            let want = try expected(testCase.expected)
            #expect(result == want, "\(testCase.name)")
            if case .disruptions(let summary) = result {
                #expect(summary.count == testCase.expected.count, "\(testCase.name)")
            }
        }
    }

    // MARK: - Texts

    private let day: TimeInterval = 86_400

    @Test func summaryCountsAndTotals() throws {
        let start = try date("2026-12-10T08:00:00+01:00")
        let one = DisruptionHistory.Disruption(start: start, end: start.addingTimeInterval(3_600))
        let four = DisruptionHistory.Summary(disruptions: Array(repeating: one, count: 4), total: 12 * day)
        #expect(DisruptionHistory.summaryText(four) == "4 Störungen in 90 Tagen, zusammen 12 Tage")
        let single = DisruptionHistory.Summary(disruptions: [one], total: 5 * 3_600)
        #expect(DisruptionHistory.summaryText(single) == "1 Störung in 90 Tagen, zusammen 5 Stunden")
    }

    @Test func goodCaseText() {
        #expect(DisruptionHistory.clearText() == "Keine Störung gemeldet in 90 Tagen")
    }

    @Test func durationText() {
        #expect(DisruptionHistory.durationText(5 * 3_600) == "5 Stunden")
        #expect(DisruptionHistory.durationText(3_600) == "1 Stunde")
        #expect(DisruptionHistory.durationText(day) == "1 Tag")
        #expect(DisruptionHistory.durationText(2 * day + 4 * 3_600) == "2 Tage 4 Stunden")
        #expect(DisruptionHistory.durationText(12 * day) == "12 Tage")
        #expect(DisruptionHistory.durationText(day + 3_600) == "1 Tag 1 Stunde")
        // Rounds down to whole hours.
        #expect(DisruptionHistory.durationText(86_399) == "23 Stunden")
        #expect(DisruptionHistory.durationText(25 * 3_600 + 1_800) == "1 Tag 1 Stunde")
    }

    @Test func rowTextWritesTheDayAndTheDuration() throws {
        let start = try date("2026-12-03T08:00:00+01:00")
        let ended = DisruptionHistory.Disruption(start: start, end: start.addingTimeInterval(2 * day + 4 * 3_600))
        #expect(DisruptionHistory.rowText(ended, language: "de") == "Ab 3. Dezember, 2 Tage 4 Stunden")
        let running = DisruptionHistory.Disruption(start: try date("2026-12-24T09:00:00+01:00"), end: nil)
        #expect(DisruptionHistory.rowText(running, language: "de") == "Seit 24. Dezember, dauert an")
    }

    // MARK: - Response parsing

    @Test func parsesTheHistoryResponse() throws {
        let url = try #require(Bundle.module.url(forResource: "status_spans_history", withExtension: "json", subdirectory: "Fixtures"))
        let parsed = try #require(AccessibilityCloudClient.parseStatusHistory(Data(contentsOf: url)))
        // The operational span and the one without a start are left out.
        #expect(parsed.count == 3)
        #expect(parsed[0].status == .outOfService)
        #expect(parsed[0].end != nil)
        #expect(parsed[1].status == .outOfService)
        #expect(parsed[1].end == nil)
        #expect(parsed[2].status == .unknown)
    }

    @Test func anEmptyListHasNoSpans() {
        #expect(AccessibilityCloudClient.parseStatusHistory(Data(#"{"docs":[],"hasNextPage":false}"#.utf8)) == [])
    }

    @Test func aBodyThatIsNoListIsAFailure() {
        #expect(AccessibilityCloudClient.parseStatusHistory(Data("nicht json".utf8)) == nil)
    }

    // MARK: - Cache

    // Single-threaded test use only: the closures run on the test's task.
    private final class FakeClock: @unchecked Sendable {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    private final class CallCounter: @unchecked Sendable {
        var count = 0
    }

    @Test func aSecondRequestWithinThirtyMinutesIsServedFromTheCache() async throws {
        let start = try date("2026-12-27T12:00:00+01:00")
        let clock = FakeClock(start)
        let calls = CallCounter()
        let store = DisruptionHistoryStore(clock: { clock.now }, fetch: { _, _ in
            calls.count += 1
            return []
        })

        _ = await store.spans(for: "101")
        clock.now = start.addingTimeInterval(29 * 60)
        _ = await store.spans(for: "101")
        #expect(calls.count == 1)

        clock.now = start.addingTimeInterval(31 * 60)
        _ = await store.spans(for: "101")
        #expect(calls.count == 2)
    }

    @Test func cacheIsPerElevator() async throws {
        let calls = CallCounter()
        let store = DisruptionHistoryStore(clock: { Date() }, fetch: { _, _ in
            calls.count += 1
            return []
        })
        _ = await store.spans(for: "101")
        _ = await store.spans(for: "102")
        #expect(calls.count == 2)
    }

    @Test func aFailedFetchIsNotCached() async throws {
        let calls = CallCounter()
        let store = DisruptionHistoryStore(clock: { Date() }, fetch: { _, _ in
            calls.count += 1
            return calls.count == 1 ? nil : []
        })
        #expect(await store.spans(for: "101") == nil)
        #expect(await store.spans(for: "101") == [])
        #expect(calls.count == 2)
    }
}
