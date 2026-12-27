import Foundation

// Past disruptions of one elevator (FR27, a11yland/Hissi#39): the rules that
// turn its raw status spans into what the elevator detail shows. Pure and
// Foundation-only; Hissi-Android carries the same rules in `:core`, both
// tested against `Fixtures/disruption_history.json`.
//
// The rules apply in the issue's order: window, merge, service break, minimum
// length, union. A running span ends at `now` for all arithmetic.
//
// A span without an end, or with a planned end still ahead, is not always
// running: the source leaves some open after the elevator was repaired
// (AccessibilityCloudClient.currentSpan, seen 2026-11-29). It runs only while
// it is the elevator's newest span and the elevator is not reported as
// working. Otherwise its real end is not on record; it is left out and counts
// as a gap, never as a guess (D3).
//
// Dates: the history writes days and months ("Ab 3. Dezember"), the one
// exception to the relative times of MonitoredElevator. The issue asks for
// dates; "vor 3 Wochen" would not say when a disruption happened.
//
// nonisolated: read from nonisolated rules and texts while the targets default
// actor isolation to MainActor.
nonisolated enum DisruptionHistory {
    static let windowDays = 90
    static let windowSeconds: TimeInterval = TimeInterval(windowDays) * 86_400
    // Out-of-service spans less than this far apart are one disruption.
    static let mergeGapSeconds: TimeInterval = 3_600
    // A disruption shorter than this does not count.
    static let minimumSeconds: TimeInterval = 3_600

    nonisolated enum Status: Equatable {
        case outOfService, unknown
    }

    // One raw span as the source reports it. `end` nil: no end on record.
    nonisolated struct Span: Equatable {
        let status: Status
        let start: Date
        let end: Date?
    }

    // One counted disruption, real start and end. `end` nil: still running.
    nonisolated struct Disruption: Equatable, Hashable {
        let start: Date
        let end: Date?
    }

    nonisolated struct Summary: Equatable {
        // Newest first.
        let disruptions: [Disruption]
        // Union of the disruptions, each clipped to the window.
        let total: TimeInterval

        var count: Int { disruptions.count }
    }

    nonisolated enum Display: Equatable {
        // `unknown` in the window but no disruption: the section is left out.
        case nothing
        // No disruption and no `unknown`: the good case.
        case clear
        case disruptions(Summary)
    }

    // The rules, in the issue's order. Pure and unit-tested. `isWorking` is
    // the elevator's current status, nil when unknown.
    static func evaluate(_ spans: [Span], isWorking: Bool? = nil, now: Date) -> Display {
        let windowStart = now.addingTimeInterval(-windowSeconds)
        // The newest start on record: a span not yet ended that began before
        // it has been superseded.
        let newestStart = spans.map(\.start).filter { $0 <= now }.max()
        var unknownSeen = false
        var periods: [Period] = []
        for span in spans {
            // Rule 1 and the window: only spans that overlap it matter, and
            // `unknown` never counts, it only sets the flag.
            let isRunning = span.end.map { $0 > now } ?? true
            let end = isRunning ? now : span.end ?? now
            guard span.start < now, end > windowStart else { continue }
            switch span.status {
            case .unknown:
                unknownSeen = true
            case .outOfService:
                // Not ended on record, but a newer span or a working elevator
                // says it is over: when, nobody knows. A gap, like `unknown`.
                if isRunning, isWorking == true || newestStart.map({ $0 > span.start }) == true {
                    unknownSeen = true
                    continue
                }
                periods.append(Period(start: span.start, end: end, isRunning: isRunning))
            }
        }

        // Rule 2: overlapping or less than an hour apart is one disruption.
        // Rule 3: a disruption inside the service break does not count.
        // Rule 4: a disruption shorter than an hour does not count.
        let remaining = merge(periods.sorted { $0.start < $1.start }).filter { period in
            !ServiceBreak.covers(from: period.start, to: period.end)
                && period.end.timeIntervalSince(period.start) >= minimumSeconds
        }

        guard !remaining.isEmpty else { return unknownSeen ? .nothing : .clear }
        let disruptions = remaining
            .map { Disruption(start: $0.start, end: $0.isRunning ? nil : $0.end) }
            .sorted { $0.start > $1.start }
        // Rule 5: the union of the remaining periods, clipped to the window.
        let total = unionLength(remaining.map { (max($0.start, windowStart), $0.end) })
        return .disruptions(Summary(disruptions: disruptions, total: total))
    }

    // An out-of-service span with its end resolved to `now` while running.
    nonisolated private struct Period {
        let start: Date
        let end: Date
        let isRunning: Bool
    }

    // `sorted` by start. Rule 2: a period that overlaps the previous one or
    // starts less than `mergeGapSeconds` after it joins it. A merged period is
    // running when any of its spans is — its end is then `now`.
    private static func merge(_ sorted: [Period]) -> [Period] {
        var merged: [Period] = []
        for period in sorted {
            if let last = merged.last, period.start.timeIntervalSince(last.end) < mergeGapSeconds {
                merged[merged.count - 1] = Period(
                    start: last.start,
                    end: max(last.end, period.end),
                    isRunning: last.isRunning || period.isRunning
                )
            } else {
                merged.append(period)
            }
        }
        return merged
    }

    // Total length of the intervals, counting overlaps once.
    private static func unionLength(_ intervals: [(start: Date, end: Date)]) -> TimeInterval {
        var total: TimeInterval = 0
        var current: (start: Date, end: Date)?
        for interval in intervals.sorted(by: { $0.start < $1.start }) where interval.end > interval.start {
            if let open = current, interval.start <= open.end {
                current = (open.start, max(open.end, interval.end))
            } else {
                if let open = current { total += open.end.timeIntervalSince(open.start) }
                current = interval
            }
        }
        if let open = current { total += open.end.timeIntervalSince(open.start) }
        return total
    }

    // MARK: - Texts (German keys; English in Shared/Localizable.xcstrings)

    // "4 Störungen in 90 Tagen, zusammen 12 Tage"
    static func summaryText(_ summary: Summary) -> String {
        let total = durationText(summary.total)
        return summary.count == 1
            ? String(localized: "1 Störung in 90 Tagen, zusammen \(total)")
            : String(localized: "\(summary.count) Störungen in 90 Tagen, zusammen \(total)")
    }

    // "Keine Störung gemeldet in 90 Tagen"
    static func clearText() -> String {
        String(localized: "Keine Störung gemeldet in 90 Tagen")
    }

    // "Ab 3. Dezember, 2 Tage 4 Stunden"; running: "Seit 24. Dezember, dauert an".
    // `language` picks the date's wording ("de" or "en"); the rest comes from
    // the catalog. Defaults to the app's language, as the API locale does.
    static func rowText(
        _ disruption: Disruption,
        language: String = AccessibilityCloudClient.requestLocale(appLocalization: Bundle.main.preferredLocalizations.first)
    ) -> String {
        let day = dayText(disruption.start, language: language)
        guard let end = disruption.end else {
            return String(localized: "Seit \(day), dauert an")
        }
        return String(localized: "Ab \(day), \(durationText(end.timeIntervalSince(disruption.start)))")
    }

    // Below 24 h whole hours: "5 Stunden", "1 Stunde". From 24 h days plus the
    // remaining hours, the hours left out when 0: "2 Tage 4 Stunden", "1 Tag",
    // "12 Tage". Rounds down to whole hours.
    static func durationText(_ seconds: TimeInterval) -> String {
        let hours = max(0, Int(seconds / 3_600))
        let days = hours / 24
        let restHours = hours % 24
        if days == 0 {
            return hoursText(hours)
        }
        let daysText = days == 1 ? String(localized: "1 Tag") : String(localized: "\(days) Tage")
        return restHours == 0 ? daysText : "\(daysText) \(hoursText(restHours))"
    }

    private static func hoursText(_ hours: Int) -> String {
        hours == 1 ? String(localized: "1 Stunde") : String(localized: "\(hours) Stunden")
    }

    // Day and month, no year, in Berlin time (the city's clock, whatever the
    // device's zone).
    private static func dayText(_ date: Date, language: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language == "en" ? "en_US" : "de_DE")
        formatter.timeZone = ServiceBreak.timeZone
        formatter.setLocalizedDateFormatFromTemplate("d MMMM")
        return formatter.string(from: date)
    }
}
