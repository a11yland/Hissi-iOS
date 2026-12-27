import Foundation

// The on-device test log of the standing alerts (a11yland/Hissi#40, step 1 and
// 2): every background run and every posted alert, with the delay between the
// provider's start of the disruption and the alert. The summary answers the
// release question of step 2: are alerts fast enough, often enough to ship?
//
// Pure model; the storage comes with the next step. nonisolated: built from
// nonisolated background code while the targets default to MainActor.
nonisolated struct AlertLog: Codable, Equatable {
    enum Kind: String, Codable, Equatable {
        case broke
        case repaired
    }

    struct Entry: Codable, Equatable {
        let postedAt: Date
        // The provider's start of the disruption (MonitoredElevator.statusSince);
        // nil when the source does not say when it began.
        let disruptionStart: Date?
        let kind: Kind
        let station: String

        // How long after the disruption began the alert went out.
        var delay: TimeInterval? {
            disruptionStart.map { postedAt.timeIntervalSince($0) }
        }
    }

    struct Summary: Equatable {
        // Logged breakdown alerts with a known delay, posted 06:00 to 22:00.
        let count: Int
        // Median of their delays; nil without any.
        let medianDelay: TimeInterval?

        static let requiredCount = 10
        static let maxMedianDelay: TimeInterval = 60 * 60

        var needsMoreData: Bool { count < Self.requiredCount }

        var meetsReleaseBar: Bool {
            guard let medianDelay, !needsMoreData else { return false }
            return medianDelay < Self.maxMedianDelay
        }
    }

    static let maxRuns = 1000
    static let maxAlerts = 200
    // Posted in the daytime window only: nights are the service break, and
    // alerts there are not what the release bar measures. 22:00 is excluded.
    static let window = 6..<22

    var runs: [Date] = []
    var alerts: [Entry] = []

    func recording(run date: Date) -> AlertLog {
        var log = self
        log.runs = Array((runs + [date]).suffix(Self.maxRuns))
        return log
    }

    func recording(alert: Entry) -> AlertLog {
        var log = self
        log.alerts = Array((alerts + [alert]).suffix(Self.maxAlerts))
        return log
    }

    func summary(timeZone: TimeZone = ServiceBreak.timeZone) -> Summary {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let delays = alerts.compactMap { entry -> TimeInterval? in
            guard entry.kind == .broke, let delay = entry.delay else { return nil }
            let hour = calendar.component(.hour, from: entry.postedAt)
            return Self.window.contains(hour) ? delay : nil
        }.sorted()
        return Summary(count: delays.count, medianDelay: Self.median(of: delays))
    }

    // Sorted input. The mean of the two middle values for an even count.
    private static func median(of sorted: [TimeInterval]) -> TimeInterval? {
        guard !sorted.isEmpty else { return nil }
        let middle = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }

    // Plain text for sharing from the device. English, ISO 8601 times in Berlin
    // time, the summary first.
    var text: String {
        let summary = summary()
        let release: String
        if summary.needsMoreData {
            release = "needs more data (\(summary.count) of \(Summary.requiredCount))"
        } else {
            release = summary.meetsReleaseBar ? "met" : "not met"
        }
        var lines = [
            "Hissi standing alerts log",
            "Breakdown alerts 06:00-22:00 Europe/Berlin: \(summary.count)",
            "Median delay: " + (summary.medianDelay.map { "\(Int($0 / 60)) min" } ?? "none"),
            "Release bar (at least \(Summary.requiredCount) alerts, median under \(Int(Summary.maxMedianDelay / 60)) min): \(release)",
            "",
            "Runs: \(runs.count)",
        ]
        lines += runs.map { "\(Self.iso($0)) run" }
        lines += ["", "Alerts: \(alerts.count)"]
        lines += alerts.map { entry in
            var line = "\(Self.iso(entry.postedAt)) \(entry.kind.rawValue) \(entry.station)"
            if let start = entry.disruptionStart {
                line += " since \(Self.iso(start))"
            }
            if let delay = entry.delay {
                line += " delay \(Int(delay / 60)) min"
            }
            return line
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func iso(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZoneSeparator: .colon, timeZone: ServiceBreak.timeZone))
    }
}
