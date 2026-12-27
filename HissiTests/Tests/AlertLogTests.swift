import Foundation
import Testing
@testable import HissiCore

// The on-device test log of the standing alerts (a11yland/Hissi#40, steps 1
// and 2): caps, the daytime filter, the median and the release bar.
@Suite struct AlertLogTests {
    private let minute: TimeInterval = 60

    private func date(_ string: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: string))
    }

    // A breakdown alert posted at `posted`, the disruption `minutes` earlier.
    private func broke(_ posted: String, minutesAfterStart minutes: Double, station: String = "S+U Pankow") throws -> AlertLog.Entry {
        let postedAt = try date(posted)
        return AlertLog.Entry(
            postedAt: postedAt,
            disruptionStart: postedAt.addingTimeInterval(-minutes * 60),
            kind: .broke,
            station: station
        )
    }

    private func log(delays: [Double], at posted: String = "2026-12-21T12:00:00+01:00") throws -> AlertLog {
        try delays.reduce(AlertLog()) { log, minutes in
            log.recording(alert: try broke(posted, minutesAfterStart: minutes))
        }
    }

    // MARK: - Caps

    @Test func runsKeepTheNewest1000() throws {
        var log = AlertLog()
        let start = try date("2026-12-01T00:00:00+01:00")
        for index in 0..<1001 {
            log = log.recording(run: start.addingTimeInterval(Double(index) * 60))
        }
        #expect(log.runs.count == 1000)
        #expect(log.runs.first == start.addingTimeInterval(60))
        #expect(log.runs.last == start.addingTimeInterval(1000 * 60))
    }

    @Test func alertsKeepTheNewest200() throws {
        var log = AlertLog()
        for index in 0..<201 {
            log = log.recording(alert: try broke("2026-12-21T12:00:00+01:00", minutesAfterStart: Double(index)))
        }
        #expect(log.alerts.count == 200)
        #expect(log.alerts.first?.delay == minute)
    }

    @Test func recordingReturnsANewLog() throws {
        let empty = AlertLog()
        let recorded = empty.recording(run: try date("2026-12-21T12:00:00+01:00"))
        #expect(empty.runs.isEmpty)
        #expect(recorded.runs.count == 1)
    }

    // MARK: - Summary

    // Only breakdowns posted 06:00 to 22:00 Berlin time count; 22:00 itself
    // is outside, 06:00 inside. Repairs, unknown delays and the night do not.
    @Test func summaryCountsOnlyDaytimeBreakdownsWithAKnownDelay() throws {
        var log = AlertLog()
        log = log.recording(alert: try broke("2026-12-21T05:59:59+01:00", minutesAfterStart: 30))
        log = log.recording(alert: try broke("2026-12-21T06:00:00+01:00", minutesAfterStart: 30))
        log = log.recording(alert: try broke("2026-12-21T21:59:59+01:00", minutesAfterStart: 30))
        log = log.recording(alert: try broke("2026-12-21T22:00:00+01:00", minutesAfterStart: 30))
        log = log.recording(alert: AlertLog.Entry(
            postedAt: try date("2026-12-21T12:00:00+01:00"), disruptionStart: nil, kind: .broke, station: "S"
        ))
        log = log.recording(alert: AlertLog.Entry(
            postedAt: try date("2026-12-21T12:00:00+01:00"),
            disruptionStart: try date("2026-12-21T11:30:00+01:00"),
            kind: .repaired,
            station: "S"
        ))
        let summary = log.summary()
        #expect(summary.count == 2)
        #expect(summary.medianDelay == 30 * minute)
    }

    @Test func medianOfAnOddCountIsTheMiddleValue() throws {
        let summary = try log(delays: [90, 10, 20]).summary()
        #expect(summary.medianDelay == 20 * minute)
    }

    @Test func medianOfAnEvenCountIsTheMeanOfTheTwoMiddleValues() throws {
        let summary = try log(delays: [100, 10, 30, 20]).summary()
        #expect(summary.medianDelay == 25 * minute)
    }

    @Test func noAlertsMeansNoMedian() {
        let summary = AlertLog().summary()
        #expect(summary.count == 0)
        #expect(summary.medianDelay == nil)
        #expect(summary.needsMoreData)
        #expect(!summary.meetsReleaseBar)
    }

    // MARK: - Release bar

    @Test func theBarNeedsTenAlertsAndAMedianUnderAnHour() throws {
        let met = try log(delays: Array(repeating: 30, count: 10)).summary()
        #expect(!met.needsMoreData)
        #expect(met.meetsReleaseBar)
    }

    @Test func nineAlertsAreNotEnoughEvenWhenFast() throws {
        let nine = try log(delays: Array(repeating: 5, count: 9)).summary()
        #expect(nine.needsMoreData)
        #expect(!nine.meetsReleaseBar)
    }

    @Test func aMedianOfExactlyAnHourFailsTheBar() throws {
        let summary = try log(delays: Array(repeating: 60, count: 10)).summary()
        #expect(!summary.needsMoreData)
        #expect(!summary.meetsReleaseBar)
    }

    @Test func aSlowMedianFailsTheBar() throws {
        let summary = try log(delays: Array(repeating: 90, count: 10)).summary()
        #expect(!summary.meetsReleaseBar)
    }

    // MARK: - Text export

    @Test func theTextExportStatesTheSummaryAndListsRunsAndAlerts() throws {
        var log = AlertLog()
        log = log.recording(run: try date("2026-12-21T12:00:00+01:00"))
        log = log.recording(alert: try broke("2026-12-21T12:30:00+01:00", minutesAfterStart: 30))
        let text = log.text
        #expect(text.contains("Breakdown alerts 06:00-22:00 Europe/Berlin: 1\n"))
        #expect(text.contains("Median delay: 30 min\n"))
        #expect(text.contains("Release bar (at least 10 alerts, median under 60 min): needs more data (1 of 10)\n"))
        #expect(text.contains("Runs: 1\n"))
        #expect(text.contains("2026-12-21T12:00:00+01:00 run\n"))
        #expect(text.contains("Alerts: 1\n"))
        #expect(text.contains("2026-12-21T12:30:00+01:00 broke S+U Pankow since 2026-12-21T12:00:00+01:00 delay 30 min"))
    }

    @Test func theTextExportWordsTheReleaseBar() throws {
        #expect(try log(delays: Array(repeating: 30, count: 10)).text.contains("): met\n"))
        #expect(try log(delays: Array(repeating: 90, count: 10)).text.contains("): not met\n"))
    }
}
