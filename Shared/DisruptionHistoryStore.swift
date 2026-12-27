import Foundation

// In-memory cache of each elevator's status history (FR27). The detail asks
// for it when it opens; a result is reused for RefreshInterval.seconds, the
// update rhythm, so opening the same detail again sends no request. A failed
// fetch is not cached. Actor like EquipmentCatalog; the fetch and the clock
// are injectable for tests.
actor DisruptionHistoryStore {
    static let shared = DisruptionHistoryStore()

    typealias Fetch = @Sendable (_ elevatorId: String, _ now: Date) async -> [DisruptionHistory.Span]?

    private struct Entry {
        let spans: [DisruptionHistory.Span]
        let fetchedAt: Date
    }

    private var entries: [String: Entry] = [:]
    private let maxAge: TimeInterval
    private let clock: @Sendable () -> Date
    private let fetch: Fetch

    init(
        maxAge: TimeInterval = RefreshInterval.seconds,
        clock: @escaping @Sendable () -> Date = { Date() },
        fetch: @escaping Fetch = { elevatorId, now in
            await AccessibilityCloudClient.fetchStatusHistory(elevatorId: elevatorId, now: now)
        }
    ) {
        self.maxAge = maxAge
        self.clock = clock
        self.fetch = fetch
    }

    // The raw spans of the window; nil when the request failed. The rules
    // (DisruptionHistory.evaluate) run on the caller's `now`.
    func spans(for elevatorId: String) async -> [DisruptionHistory.Span]? {
        let now = clock()
        if let entry = entries[elevatorId], now.timeIntervalSince(entry.fetchedAt) < maxAge {
            return entry.spans
        }
        guard let spans = await fetch(elevatorId, now) else { return nil }
        entries[elevatorId] = Entry(spans: spans, fetchedAt: now)
        return spans
    }
}
