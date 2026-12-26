import AppIntents
import Foundation
import Combine

@MainActor
class ElevatorMonitorService: ObservableObject {
    // One instance for the iPhone's window and the CarPlay scene: either can
    // run without the other, and both show the same favorites and statuses.
    static let shared = ElevatorMonitorService()

    @Published var elevators: [MonitoredElevator]
    @Published var isLoading = false
    // Favorites the last refresh could not reach. They keep the status they
    // showed; the list says so (failureNotice). Cleared only by a refresh
    // that reaches them, not at the start of the next one, so the notice
    // doesn't flicker and isn't re-announced by every poll.
    @Published private(set) var failedIds: Set<String> = []
    // What the last refresh has to say to VoiceOver (RefreshAnnouncement), or
    // nil. A new value per refresh, so the same sentence twice in a row is
    // still spoken twice.
    @Published private(set) var announcement: Announcement?

    struct Announcement: Equatable {
        let id = UUID()
        let message: String
        // Carries a failed refresh — the view adds the error haptic.
        var isError = false
        // Answers the user's own action (a favorite toggle): spoken at high
        // priority, so the focused element's new label or the row that takes
        // a removed row's place doesn't cut it off.
        var isHighPriority = false
    }

    // The fixed line under the headline while favorites couldn't be
    // refreshed; derived, so removing a favorite updates it.
    var failureNotice: RefreshFailureNotice? {
        RefreshFailureNotice(elevators: elevators, failedIds: failedIds)
    }
    // Favorites from before the transit.accessibility.cloud migration were
    // deleted once (their old ids don't exist in the new API) — surfaced as a
    // dismissible notice in the favorites area.
    @Published var showsLegacyRemovalNotice: Bool
    // How the favorites list is sorted. The stored array is always in the
    // displayed order, so this only steers writes — the widget and the watch
    // mirror whatever order lands in the store.
    @Published private(set) var order: FavoritesOrder

    private init() {
        FavoritesStore.migrateIfNeeded()
        FavoritesStore.removeLegacyFavoritesIfNeeded()
        FavoritesStore.backfillAddedAtIfNeeded()
        FavoritesStore.adoptBrokenFirstDefaultIfNeeded()
        #if DEBUG
        if DemoMode.seedsFavorites {
            // In the default order, as a fresh install would show them.
            FavoritesStore.replace(
                with: FavoritesOrdering.apply(.default, to: DemoFixtures.favorites(from: DemoFixtures.catalog())),
                order: .default
            )
        }
        #endif
        // After the one-time migrations, so iCloud never receives a list they
        // are about to clean up, and before the first read, so the cloud copy
        // already on the device (a reinstall) is what the list starts with.
        FavoritesCloudSync.shared.start()
        showsLegacyRemovalNotice = FavoritesStore.removalNoticePending
        order = FavoritesStore.order
        elevators = FavoritesStore.load()
        loadCache()
        // A cloud copy that arrives later — another device, or iCloud's
        // initial download after a reinstall.
        FavoritesCloudSync.shared.onChange = { [weak self] in self?.cloudFavoritesChanged() }
    }

    // Another device (or iCloud's initial download) changed the favorites:
    // take them over like a local toggle would — same mirrors, same shortcut
    // set — and fetch statuses for elevators this device hasn't seen yet.
    private func cloudFavoritesChanged() {
        order = FavoritesStore.order
        elevators = FavoritesStore.load()
        loadCache()
        HissiShortcuts.updateAppShortcutParameters()
        fanOut()
        if elevators.contains(where: { $0.isWorking == nil }) {
            Task { await refresh() }
        }
    }

    func dismissLegacyRemovalNotice() {
        FavoritesStore.dismissRemovalNotice()
        showsLegacyRemovalNotice = false
    }

    // A refresh the user actually asked for — pull-to-refresh or the toolbar
    // button. Donated so the system can learn *when* checking elevators matters
    // to this person and propose it back (Siri Suggestions, Spotlight), with
    // the wording from CheckElevatorsIntent.predictionConfiguration.
    //
    // Deliberately not on every refresh: the 30-minute poll, the on-appear load
    // and the foreground refresh happen whether or not anyone wanted them, and
    // donating those would teach the system a pattern the user never expressed.
    func refreshRequestedByUser() async {
        // try? on purpose: a donation is a hint to the system, and losing one
        // must never cost the user their refresh.
        _ = try? await IntentDonationManager.shared.donate(intent: CheckElevatorsIntent())
        await refresh(requestedByUser: true)
    }

    // `requestedByUser`: only such a refresh answers "no change" to VoiceOver.
    func refresh(requestedByUser: Bool = false) async {
        isLoading = true
        let current = elevators
        let noticeWasShown = failureNotice != nil
        let (updated, failed) = await ElevatorRefresher.refreshAll(current)
        // Seed-id favorites (created from a seed preview or the offline seed
        // fallback) can come back under their live identity, bridged via the
        // operator inventory number — persist the id migration so the store,
        // widget and watch use the live id from now on.
        let migrated = Dictionary(uniqueKeysWithValues: zip(current, updated).compactMap { old, new in
            old.id != new.id ? (old.id, new) : nil
        })
        FavoritesStore.migrateIds(migrated)
        if !migrated.isEmpty { FavoritesCloudSync.shared.upload() }
        // Mirror the store's dedup: a seed-id and a live-id favorite of the
        // same elevator collapse into one entry once the bridge unifies them.
        var seen = Set<String>()
        // "Störungen zuerst" follows the statuses that just arrived (the
        // fan-out below stores the same order).
        elevators = FavoritesOrdering.apply(order, to: updated.filter { seen.insert($0.id).inserted })
        failedIds = failed
        let notice = failureNotice
        var messages: [String] = []
        if let message = RefreshAnnouncement.message(
            previous: current,
            current: elevators,
            requestedByUser: requestedByUser,
            failed: !failed.isEmpty
        ) {
            messages.append(message)
        }
        let announcesFailure = RefreshFailureNotice.shouldAnnounce(
            notice, wasShown: noticeWasShown, requestedByUser: requestedByUser
        )
        if announcesFailure, let notice {
            messages.append(notice.spokenMessage())
        }
        if !messages.isEmpty {
            announcement = Announcement(message: messages.joined(separator: " "), isError: announcesFailure)
        }
        await RefreshFanOut.distribute(elevators, previous: current)
        isLoading = false
    }

    // MARK: - Order

    // Switching back to "zuletzt hinzugefügt" re-sorts the stored list; the
    // mirrors learn the new order right away instead of at their next refresh.
    func setOrder(_ order: FavoritesOrder) {
        guard order != self.order else { return }
        FavoritesStore.setOrder(order)
        self.order = order
        // Re-sorted in place rather than re-read: the in-memory list carries
        // the freshest statuses, the store only what was last persisted.
        elevators = FavoritesOrdering.apply(order, to: elevators)
        fanOut()
    }

    // A drag is what puts the list into manual mode — re-deriving the order
    // afterwards would silently undo it.
    func move(from source: IndexSet, to destination: Int) {
        let reordered = FavoritesOrdering.moved(elevators, from: source, to: destination)
        guard reordered.map(\.id) != elevators.map(\.id) else { return }
        FavoritesStore.setManualOrder(reordered)
        elevators = reordered
        order = .manual
        fanOut()
    }

    // MARK: - Favorites

    func isFavorite(_ id: String) -> Bool {
        elevators.contains { $0.id == id }
    }

    // Every toggle — list swipe, search star, detail toolbar — is confirmed
    // to VoiceOver (FavoriteFeedback; WCAG 4.1.3).
    func toggleFavorite(_ elevator: MonitoredElevator) {
        let adding = !isFavorite(elevator.id)
        announcement = Announcement(
            message: FavoriteFeedback.message(for: elevator, added: adding),
            isHighPriority: true
        )
        if !adding {
            FavoritesStore.remove(elevator.id)
            elevators.removeAll { $0.id == elevator.id }
        } else {
            // Same stamp on both sides, so store and view agree on where the
            // new favorite sits (newest first).
            let now = Date()
            FavoritesStore.add(elevator, now: now)
            elevators = FavoritesOrdering.apply(
                order, to: FavoritesOrdering.inserting(elevator, into: elevators, at: now)
            )
            // Search results can carry no status (e.g. a superseded catalog
            // build) — fetch it now instead of waiting for the next cycle.
            if elevator.isWorking == nil {
                Task { await refresh() }
            }
        }
        // The per-elevator App Shortcut set is enumerated from the favorites,
        // so a toggle changes which phrases exist.
        HissiShortcuts.updateAppShortcutParameters()
        // Every mirror learns the change now instead of at its next scheduled
        // refresh; a running live status monitors the favorites as a set, so
        // removing the last one ends it instead of leaving an empty activity.
        fanOut()
    }

    // "Rückgängig" after a removal from the list: the favorite goes back
    // where it stood and is confirmed like an add. The undo has no time
    // limit, so the status it comes back with may be old while the list's
    // "Geprüft" (the newest check of all favorites) looks fresh: it is
    // refreshed right away, and a refresh that fails marks the row as not
    // updated (FR10).
    func restoreFavorite(_ elevator: MonitoredElevator, at index: Int) {
        guard !isFavorite(elevator.id) else { return }
        announcement = Announcement(
            message: FavoriteFeedback.message(for: elevator, added: true),
            isHighPriority: true
        )
        FavoritesStore.restore(elevator, at: index)
        elevators = FavoritesOrdering.restoring(elevator, into: elevators, at: index, order: order)
        HissiShortcuts.updateAppShortcutParameters()
        fanOut()
        Task { await refresh() }
    }

    // Pushes the current favorites to every mirror (cache, widget timelines,
    // watch, live status) — the same fan-out a refresh ends with — and the
    // membership to iCloud (a no-op when iCloud already holds it).
    private func fanOut() {
        FavoritesCloudSync.shared.upload()
        let current = elevators
        Task { await RefreshFanOut.distribute(current) }
    }

    private func loadCache() {
        let cached = ElevatorCache.load()
        guard !cached.isEmpty else { return }
        for i in elevators.indices {
            if let hit = cached.first(where: { $0.id == elevators[i].id }) {
                // Favorites stay authoritative for identity and placement —
                // the cache only supplies the status.
                let index = elevators[i].elevatorIndex
                let addedAt = elevators[i].addedAt
                elevators[i] = hit
                elevators[i].elevatorIndex = index
                elevators[i].addedAt = addedAt
            }
        }
    }

    private func saveCache() {
        ElevatorCache.save(elevators)
    }
}
