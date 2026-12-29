import Foundation

// The service break: the nights to Monday through Friday, 00:00 to 05:00
// (Europe/Berlin). The provider reports about 148 elevators as out of service
// in those hours, without a breakdown; in the nights to Saturday and Sunday
// trains run through and it reports none (a11yland/Hissi#39). One definition
// for the alerts (FR21a) and the disruption history (FR27); Hissi-Android
// carries the same in `:core`, both tested against
// `Fixtures/service_break.json`.
//
// Pure and Foundation-only. nonisolated: read from nonisolated rules while
// the targets default actor isolation to MainActor.
nonisolated enum ServiceBreak {
    static let timeZone = TimeZone(identifier: "Europe/Berlin")!
    static let startHour = 0
    static let endHour = 5
    // Calendar weekdays (1 = Sunday) on whose early morning the break lies.
    static let weekdays: Set<Int> = [2, 3, 4, 5, 6]

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }()

    static func contains(_ date: Date) -> Bool {
        interval(containing: date) != nil
    }

    // The service break `date` lies in. Its end is not part of it.
    static func interval(containing date: Date) -> DateInterval? {
        let parts = calendar.dateComponents([.weekday, .hour], from: date)
        guard let weekday = parts.weekday, let hour = parts.hour,
              weekdays.contains(weekday), (startHour..<endHour).contains(hour)
        else { return nil }
        let day = calendar.startOfDay(for: date)
        guard let start = calendar.date(bySettingHour: startHour, minute: 0, second: 0, of: day),
              let end = calendar.date(bySettingHour: endHour, minute: 0, second: 0, of: day)
        else { return nil }
        return DateInterval(start: start, end: end)
    }

    // Whether a period lies entirely within one service break. A period that
    // ends exactly with the break does.
    static func covers(from start: Date, to end: Date) -> Bool {
        guard start <= end, let night = interval(containing: start) else { return false }
        return end <= night.end
    }
}
