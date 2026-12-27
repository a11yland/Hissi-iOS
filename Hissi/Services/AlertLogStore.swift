import Foundation

// Storage of the standing alerts' test log (AlertLog) as JSON in the app's
// Application Support directory. Only the app writes it, so not the App Group.
// No file-timestamp APIs here: they would need a privacy-manifest entry.
//
// A record reads, changes and writes the file. The background task records a
// run on its own queue while an alert is recorded on the main actor, so the
// lock keeps one from overwriting the other.
nonisolated enum AlertLogStore {
    private static let fileName = "standing-alerts-log.json"
    private static let lock = NSLock()

    private static var fileURL: URL? {
        guard let support = try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) else { return nil }
        return support.appendingPathComponent(fileName)
    }

    static func load() -> AlertLog {
        guard let url = fileURL,
              let data = try? Data(contentsOf: url),
              let log = try? JSONDecoder().decode(AlertLog.self, from: data)
        else { return AlertLog() }
        return log
    }

    static func save(_ log: AlertLog) {
        guard let url = fileURL else { return }
        do {
            try JSONEncoder().encode(log).write(to: url, options: .atomic)
        } catch {
            print("Could not save alert log: \(error)")
        }
    }

    static func recordRun(at date: Date) {
        lock.withLock { save(load().recording(run: date)) }
    }

    static func record(alert: AlertLog.Entry) {
        lock.withLock { save(load().recording(alert: alert)) }
    }
}
