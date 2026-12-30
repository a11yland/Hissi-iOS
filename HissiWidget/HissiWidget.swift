import WidgetKit
import SwiftUI
import UIKit

// Internal, not private: the Live Activity (LiveStatusActivity.swift) and the
// nearby widget draw the same palette. Unlike the accessory families the
// Home Screen families render in full colour, so they can use it: the app's
// cream/dark ground, the status pairs (symbol colour + darker text variant)
// and the mark as the app's identity in the tile.
extension ElevatorSummary.Verdict {
    // The verdict as a status, for its colours: anything that is not a clear
    // "broken" or "all working" reads as unknown.
    var status: ElevatorStatus {
        switch self {
        case .broken:     .broken
        case .allWorking: .working
        case .unknown, .noFavorites, .awaitingSync: .unknown
        }
    }
}

extension View {
    // The palette's ground behind a Home Screen family — and the palette's
    // dark half wherever that ground is not drawn (HissiWidgetGround).
    func hissiWidgetBackground() -> some View {
        modifier(HissiWidgetGround())
    }
}

// StandBy (also iPhone Duo's night-stand view), HomeView and CarPlay remove
// the container background and draw the tile on black; StandBy's night mode
// then renders it vibrant, desaturated and tinted red by luminance. The
// palette's light half is made for the cream ground — dark status text and
// lilac on black would be unreadable — so without the ground, or outside full
// colour, the content resolves the palette's dark half instead: the same pairs
// the app draws on its deep purple ground (PaletteTests), light enough to keep
// their brightness under the tint. On a tinted or clear Home Screen (accented)
// the system replaces every colour with one per group anyway; there the
// status sits in the accent group (hissiStatusAccent). Shape and word carry
// the status either way.
struct HissiWidgetGround: ViewModifier {
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, Self.scheme(
                showsBackground: showsBackground,
                fullColor: renderingMode == .fullColor,
                system: colorScheme))
            .containerBackground(Color.hissiBackground, for: .widget)
    }

    static func scheme(showsBackground: Bool, fullColor: Bool, system: ColorScheme) -> ColorScheme {
        showsBackground && fullColor ? system : .dark
    }
}

extension View {
    // The status — symbol and word or count — is the tile's accent group in
    // the accented rendering mode; station names, captions and the mark stay
    // in the primary group. iOS and macOS tint both groups white, so this
    // shows only where the system colours the groups apart.
    func hissiStatusAccent() -> some View {
        widgetAccentable()
    }
}

// The mark as the tile's identity, sized to sit in a caption line.
struct WidgetMark: View {
    var height: CGFloat = 16

    var body: some View {
        LogoMark()
            .frame(height: height)
            .accessibilityHidden(true)
    }
}

// The all-clear, shared by every home-screen family: with nothing to list,
// the mark takes the room and the verdict is one line in the status pair —
// the same wording every other surface speaks (ElevatorSummary).
struct WidgetAllClearView: View {
    let label: String
    var markHeight: CGFloat = 48

    var body: some View {
        VStack(spacing: 10) {
            WidgetMark(height: markHeight)
            HStack(spacing: 5) {
                Image(systemName: ElevatorStatus.working.symbolName)
                    .foregroundStyle(ElevatorStatus.working.symbolColor)
                Text(label)
                    .foregroundStyle(ElevatorStatus.working.textColor)
            }
            .font(.subheadline.weight(.semibold))
            .hissiStatusAccent()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// systemSmall while the system redacts it as a placeholder: HomeView's widget
// picker shows iPhone widgets that way, not with the gallery snapshot, and the
// grey bars all but vanish on its black ground. The mark and the widget's name
// stay visible instead. Never sample statuses here: the same placeholder can
// stand on the Home Screen until the first timeline arrives, where "2 außer
// Betrieb" would be a false report.
struct WidgetPlaceholderView: View {
    let title: LocalizedStringKey

    var body: some View {
        VStack(spacing: 10) {
            WidgetMark(height: 40)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .unredacted()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
    }
}

private func statusLabel(_ working: Bool?) -> String {
    ElevatorStatus(isWorking: working).shortLabel
}

private func statusText(_ text: String, _ status: ElevatorStatus) -> some View {
    Text(text).foregroundStyle(status.textColor).hissiStatusAccent()
}

// MARK: - Fetching

// Favorites (membership + index) overlaid with the iPhone app's cache for the
// freshest known status. No network — used for fast snapshots.
private func cachedElevators() -> [MonitoredElevator] {
    let cache = ElevatorCache.load()
    return FavoritesStore.load().map { favorite -> MonitoredElevator in
        guard var merged = cache.first(where: { $0.id == favorite.id }) else { return favorite }
        merged.elevatorIndex = favorite.elevatorIndex
        return merged
    }
}

private func fetchAllElevators() async -> [MonitoredElevator] {
    // Two widget kinds share this logic and reload together — when the cache
    // was written moments ago (the other kind, or the app right before it
    // reloaded the timelines), answer from it instead of repeating the fetch.
    let cached = cachedElevators()
    if let checked = cached.compactMap(\.lastChecked).max(),
       Date().timeIntervalSince(checked) < RefreshInterval.cacheReuseSeconds {
        return cached
    }
    // Migrated ids are deliberately not persisted here — the widget mirrors
    // the favorites, the app owns them and persists the migration on its next
    // refresh; the catalog resolves old ids via legacyId either way.
    let (updated, _) = await ElevatorRefresher.refreshAll(cached)
    ElevatorCache.save(updated)
    return updated
}

// MARK: - Timeline

struct LiftEntry: TimelineEntry {
    let date: Date
    let elevators: [MonitoredElevator]

    // The aggregate verdict — shared with the watch complications so the same
    // situation reads the same on every surface.
    var summary: ElevatorSummary { ElevatorSummary(elevators) }
    var brokenCount: Int { summary.brokenCount }
    var unknownCount: Int { summary.unknownCount }

    // Rank in the Smart Stack: a broken elevator ranks highest, unknown status
    // mid, all-clear stays at baseline so it doesn't crowd the stack.
    var relevance: TimelineEntryRelevance? {
        TimelineEntryRelevance(score: summary.relevanceScore)
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> LiftEntry {
        LiftEntry(date: .now, elevators: previewElevators(showBroken: true))
    }

    func getSnapshot(in context: Context, completion: @escaping (LiftEntry) -> Void) {
        // Snapshot must render fast: preview data in the gallery, otherwise the
        // cache — no network round-trip. getTimeline does the live fetch.
        let elevators = context.isPreview ? previewElevators(showBroken: true) : cachedElevators()
        completion(LiftEntry(date: .now, elevators: StatusExpiry.apply(elevators, asOf: .now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LiftEntry>) -> Void) {
        Task {
            let elevators = await fetchAllElevators()
            let now = Date.now
            // One entry for now, one for each moment a status expires
            // (FR14a): if no reload gets through after this one, the widget
            // still turns to "unknown" on its own instead of repeating the
            // last verdict. A failed fetch answered from the cache, so an
            // entry may be expired from the start.
            let entries = StatusExpiry.timelineDates(elevators, from: now).map {
                LiftEntry(date: $0, elevators: StatusExpiry.apply(elevators, asOf: $0))
            }
            let next = Calendar.current.date(byAdding: .minute, value: RefreshInterval.minutes, to: now) ?? now
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }
}

private func previewElevators(showBroken: Bool) -> [MonitoredElevator] {
    // Six, not four: enough to fill the large family and to make medium show
    // its "+ n weitere" overflow line in the gallery preview.
    [
        ("900130002", "13", "S+U Pankow", "U-Bahnsteig", true),
        ("900130011", "367", "U Vinetastr.", "Bahnsteig", !showBroken),
        ("900100013", "356", "U Spittelmarkt", "Bahnsteig", true),
        ("900100011", "357", "U Stadtmitte", "Bahnsteig", !showBroken),
        ("900100014", "324", "U Märkisches Museum", "Bahnsteig", true),
        ("900120005", "412", "S Ostkreuz", "Zugang Sonntagstr.", true),
    ].map { s, e, name, desc, working in
        MonitoredElevator(
            id: "\(s)-\(e)",
            stationId: s,
            elevatorId: e,
            stationName: name,
            elevatorDescription: desc,
            isWorking: working,
            lastChecked: .now,
            // The gallery preview shows the duration line too.
            statusSince: working ? nil : Date.now.addingTimeInterval(-26 * 3600)
        )
    }
}

// MARK: - Views

struct HissiWidgetSmallView: View {
    @Environment(\.redactionReasons) private var redactionReasons
    let entry: LiftEntry

    var body: some View {
        if redactionReasons.contains(.placeholder) {
            WidgetPlaceholderView(title: "Aufzug-Status")
                .hissiWidgetBackground()
        } else {
            tile
        }
    }

    private var tile: some View {
        Group {
            if entry.summary.verdict == .allWorking {
                // Nothing to count: the mark grows and the verdict is the
                // one line.
                WidgetAllClearView(label: entry.summary.label, markHeight: 40)
            } else {
                VStack(spacing: 6) {
                    // The mark, top-leading, is the tile's identity; the
                    // verdict below it gets the rest of the room.
                    WidgetMark()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                    if entry.elevators.isEmpty {
                        // Without favorites there is nothing to monitor —
                        // "Alle in Betrieb" here would be a false all-clear.
                        Image(systemName: "star")
                            .font(.title2)
                            .foregroundStyle(Color.hissiTextSecondary)
                        Text("Keine Favoriten")
                            .font(.caption)
                            .foregroundStyle(Color.hissiTextSecondary)
                    } else if entry.brokenCount > 0 {
                        verdict(.broken, number: "\(entry.brokenCount)", caption: "außer Betrieb")
                    } else {
                        verdict(.unknown, number: "\(entry.unknownCount)", caption: "unbekannt")
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .hissiWidgetBackground()
        // One element, one sentence — instead of symbol/number/caption as
        // three separate VoiceOver stops. The widget's app identity comes
        // from the system (widget display name).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.summary.label)
    }

    @ViewBuilder
    private func verdict(_ status: ElevatorStatus, number: String, caption: LocalizedStringKey) -> some View {
        Image(systemName: status.symbolName)
            .font(.title2)
            .foregroundStyle(status.symbolColor)
            .hissiStatusAccent()
        Text(number)
            .font(.system(size: 32, weight: .bold, design: .rounded))
            .foregroundStyle(status.textColor)
            .hissiStatusAccent()
        Text(caption)
            .font(.caption2)
            .foregroundStyle(Color.hissiTextSecondary)
    }
}

// Shared by systemMedium and systemLarge: same rows, different cap. The
// rows are the elevators that are *not* working — broken first, then
// unknown — under a header line with the mark and the aggregate verdict;
// a working elevator is no news, so an all-clear lists nothing and shows
// the mark large instead.
struct HissiWidgetListView: View {
    let entry: LiftEntry
    let maxRows: Int

    // Broken elevators first — the shared urgency order, which the Live
    // Activity's row list uses as well — and only what is not working.
    private var affected: [MonitoredElevator] {
        ElevatorRanking.byUrgency(entry.elevators).filter { $0.isWorking != true }
    }

    var body: some View {
        Group {
            if entry.elevators.isEmpty {
                VStack(spacing: 6) {
                    WidgetMark()
                    Image(systemName: "star")
                        .font(.title3)
                        .foregroundStyle(Color.hissiTextSecondary)
                    Text("Keine Favoriten")
                        .font(.caption)
                        .foregroundStyle(Color.hissiTextSecondary)
                }
            } else if entry.summary.verdict == .allWorking {
                WidgetAllClearView(label: entry.summary.label, markHeight: 56)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(entry.summary.label)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    header
                    ForEach(affected.prefix(maxRows)) { elevator in
                        row(elevator)
                    }
                    if affected.count > maxRows {
                        Text("+ \(affected.count - maxRows) weitere")
                            .font(.caption2)
                            .foregroundStyle(Color.hissiTextSecondary)
                    }
                    // Taller than its content whenever there are few
                    // favorites — pin the rows to the top instead of letting
                    // them float in the middle of the tile.
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
            }
        }
        .hissiWidgetBackground()
    }

    private var header: some View {
        let status = entry.summary.verdict.status
        return HStack(spacing: 6) {
            WidgetMark()
            Image(systemName: entry.summary.symbolName)
                .font(.caption)
                .foregroundStyle(status.symbolColor)
                .hissiStatusAccent()
            Text(entry.summary.label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(status.textColor)
                .lineLimit(1)
                .hissiStatusAccent()
            Spacer()
        }
        .padding(.bottom, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.summary.label)
    }

    private func row(_ elevator: MonitoredElevator) -> some View {
        let status = ElevatorStatus(isWorking: elevator.isWorking)
        return HStack(spacing: 8) {
            Image(systemName: status.symbolName)
                .font(.caption)
                .foregroundStyle(status.symbolColor)
                .hissiStatusAccent()
            VStack(alignment: .leading, spacing: 0) {
                Text(elevator.stationName)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                if !elevator.elevatorDescription.isEmpty {
                    Text(elevator.elevatorDescription)
                        .font(.caption2)
                        .foregroundStyle(Color.hissiTextSecondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            // Status over its duration ("Defekt" / "seit 3 Tagen"), next to
            // the two-line station block — the row grows no taller. Dated
            // against the entry, not the wall clock: the tile is a snapshot.
            VStack(alignment: .trailing, spacing: 0) {
                statusText(statusLabel(elevator.isWorking), status)
                    .font(.caption2.weight(.medium))
                if let since = elevator.statusSinceLabel(now: entry.date) {
                    Text(since)
                        .font(.caption2)
                        .foregroundStyle(Color.hissiTextSecondary)
                        .lineLimit(1)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        // One row, one sentence for VoiceOver.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(elevator.spokenRow(now: entry.date))
    }
}

// MARK: - Lock Screen / StandBy (accessory families)

// The Lock Screen renders widgets in vibrant mode, which flattens everything to
// a single tint — so these views carry the status in the symbol's *shape* and
// in words, never in colour, and skip the app's status palette entirely. They
// show the same aggregate verdict as the watch complications (FR13); the
// per-elevator list stays with the Home Screen families and the app.
//
// Identity is the logo, never the name (FR16): the mark next to the status in
// rectangular and inline; circular spends its space on the status shape. The
// mark is drawn in one ink (LogoMark(monochrome:)) — vibrant mode would turn
// the palette's lilac and green into two unrelated greys. VoiceOver speaks
// `spokenLabel`, which names the subject ("2 Lifte außer Betrieb"), not the
// app. Without favorites (FR16a) the logo stands alone (circular) or next to
// "Keine Favoriten" (rectangular, inline), read as "Keine Lift-Favoriten".

struct HissiAccessoryCircularView: View {
    let entry: LiftEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if entry.summary.verdict == .noFavorites {
                LogoMark(monochrome: true)
                    .padding(13)
            } else {
                Image(systemName: entry.summary.symbolName)
                    .font(.system(size: 20, weight: .semibold))
            }
        }
        .containerBackground(.clear, for: .widget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.summary.spokenLabel)
    }
}

struct HissiAccessoryRectangularView: View {
    let entry: LiftEntry

    var body: some View {
        HStack(spacing: 6) {
            LogoMark(monochrome: true)
                .frame(height: 30)
            // The family's width differs by device: on iPhone Duo's outer
            // display not even "Alle in Betrieb" fits on one line beside the
            // logo. The status is the message and is never cut off: it wraps
            // onto a second line, and only where the height doesn't allow
            // that (a long station name below) it shrinks onto one.
            ViewThatFits(in: .vertical) {
                content(statusLines: 2)
                content(statusLines: 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.clear, for: .widget)
        // One element, one sentence — not logo/status/station as three stops.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [entry.summary.spokenLabel, entry.summary.detailLine]
                .compactMap { $0 }
                .joined(separator: ", ")
        )
    }

    private func content(statusLines: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            status
                .font(.headline)
                .lineLimit(statusLines)
                .minimumScaleFactor(0.6)
            // The lines the family has left name the station actually
            // affected — an all-clear needs no elaboration.
            if let detail = entry.summary.detailLine {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    // The symbol is part of the text, so a second line starts below it and
    // has the full width — "unbekannt" would barely fit beside it.
    private var status: Text {
        let label = Text(entry.summary.label)
        guard entry.summary.verdict != .noFavorites else { return label }
        return Text(Image(systemName: entry.summary.symbolName)).font(.caption)
            + Text(verbatim: " ")
            + label
    }
}

struct HissiAccessoryInlineView: View {
    let entry: LiftEntry
    @Environment(\.displayScale) private var displayScale

    // One line next to the Lock Screen clock: the family takes one image and
    // text, so the mark comes in as a template image (only its shape survives)
    // before the shortest form of the verdict — "Keine Favoriten" without any.
    var body: some View {
        Label {
            Text(entry.summary.shortLabel)
        } icon: {
            LogoMark.image(pointSize: 16, scale: displayScale)
        }
        .containerBackground(.clear, for: .widget)
        // The short text is for the line's width; VoiceOver gets the full
        // sentence — "?" would be read out as a question mark.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.summary.spokenLabel)
    }
}

struct HissiWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    let entry: LiftEntry

    var body: some View {
        // A tap opens the favorites, with the list visible (FR23).
        content.widgetURL(AppDeepLink.favorites.url)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            HissiAccessoryCircularView(entry: entry)
        case .accessoryRectangular:
            HissiAccessoryRectangularView(entry: entry)
        case .accessoryInline:
            HissiAccessoryInlineView(entry: entry)
        case .systemSmall:
            HissiWidgetSmallView(entry: entry)
        case .systemLarge:
            HissiWidgetListView(entry: entry, maxRows: 8)
        default:
            HissiWidgetListView(entry: entry, maxRows: 3)
        }
    }
}

// MARK: - Widget

// The declaration order here is the order the widget gallery lists them under
// the app, so the hero use case ("is my route okay?") goes first.
@main
struct HissiWidgetBundle: WidgetBundle {
    var body: some Widget {
        HissiWidget()
        HissiFavoritesWidget()
        NearbyWidget()
        // Not a gallery tile: a Live Activity is started from the app, so its
        // position here is irrelevant to what the user browses. None on Mac.
        #if !targetEnvironment(macCatalyst)
        LiveStatusActivity()
        #endif
    }
}

struct HissiWidget: Widget {
    // The gallery already groups tiles under the app name, so the display name
    // spends its one line on what the widget *does* instead of repeating
    // "Hissi". The kind stays untouched — it is the widget's identity, and
    // changing it would orphan every already-placed instance.
    let kind = "HissiWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            HissiWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Aufzug-Status")
        .description("Status der überwachten Aufzüge.")
        // Home Screen / StandBy plus the three Lock Screen accessory families.
        .supportedFamilies([
            .systemSmall, .systemMedium,
            .accessoryCircular, .accessoryRectangular, .accessoryInline,
        ])
    }
}

// The second gallery tile, and deliberately a separate widget rather than
// another family on the first one: a widget kind is what the gallery lists, so
// folding systemLarge into HissiWidget would have added a size option nobody
// browsing the gallery ever sees. Large earns its own tile because it answers a
// different question — not "is anything broken?" but "show me all of them".
struct HissiFavoritesWidget: Widget {
    let kind = "HissiFavoritesWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            HissiWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Alle Favoriten")
        .description("Alle überwachten Aufzüge in einer Liste.")
        .supportedFamilies([.systemLarge])
    }
}

// MARK: - Previews

#Preview("Small", as: .systemSmall) {
    HissiWidget()
} timeline: {
    LiftEntry(date: .now, elevators: previewElevators(showBroken: false))
}

#Preview("Medium", as: .systemMedium) {
    HissiWidget()
} timeline: {
    LiftEntry(date: .now, elevators: previewElevators(showBroken: true))
}

#Preview("Large", as: .systemLarge) {
    HissiFavoritesWidget()
} timeline: {
    LiftEntry(date: .now, elevators: previewElevators(showBroken: true))
    LiftEntry(date: .now, elevators: previewElevators(showBroken: false))
    LiftEntry(date: .now, elevators: [])
}

// Without the container background (StandBy, HomeView, CarPlay): the views on
// black in the palette's dark half, as HissiWidgetGround resolves them there.
// The widget preview canvas can't remove the background itself.
#Preview("Small ohne Hintergrund") {
    HissiWidgetSmallView(entry: LiftEntry(date: .now, elevators: previewElevators(showBroken: true)))
        .frame(width: 170, height: 170)
        .environment(\.colorScheme, .dark)
        .background(.black)
}

// What HomeView's widget picker shows.
#Preview("Small Platzhalter ohne Hintergrund") {
    HissiWidgetSmallView(entry: LiftEntry(date: .now, elevators: previewElevators(showBroken: true)))
        .redacted(reason: .placeholder)
        .frame(width: 170, height: 170)
        .environment(\.colorScheme, .dark)
        .background(.black)
}

#Preview("Medium ohne Hintergrund") {
    HissiWidgetListView(entry: LiftEntry(date: .now, elevators: previewElevators(showBroken: true)), maxRows: 3)
        .frame(width: 364, height: 170)
        .environment(\.colorScheme, .dark)
        .background(.black)
}

#Preview("Lock Screen circular", as: .accessoryCircular) {
    HissiWidget()
} timeline: {
    LiftEntry(date: .now, elevators: previewElevators(showBroken: false))
    LiftEntry(date: .now, elevators: previewElevators(showBroken: true))
    LiftEntry(date: .now, elevators: [])
}

#Preview("Lock Screen rectangular", as: .accessoryRectangular) {
    HissiWidget()
} timeline: {
    LiftEntry(date: .now, elevators: previewElevators(showBroken: true))
    LiftEntry(date: .now, elevators: previewElevators(showBroken: false))
    LiftEntry(date: .now, elevators: [])
}

// Roughly the size iPhone Duo's outer display gives the family, estimated from
// a device screenshot; the canvas only knows the selected device's size.
#Preview("Lock Screen rectangular, iPhone Duo") {
    VStack(spacing: 16) {
        ForEach([false, true], id: \.self) { showBroken in
            HissiAccessoryRectangularView(
                entry: LiftEntry(date: .now, elevators: previewElevators(showBroken: showBroken))
            )
            .frame(width: 140, height: 58)
            .border(.gray)
        }
    }
}

#Preview("Lock Screen inline", as: .accessoryInline) {
    HissiWidget()
} timeline: {
    LiftEntry(date: .now, elevators: previewElevators(showBroken: true))
    LiftEntry(date: .now, elevators: [])
}
