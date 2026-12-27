import SwiftUI

// First-launch welcome and per-release "Was ist neu", both in the familiar
// Apple onboarding shape: title, a handful of feature rows, one filled
// button. Seen-state is stamped in onDisappear so swipe-down counts too.

extension WelcomeGate.Sheet: Identifiable {
    var id: String {
        switch self {
        case .welcome:                 "welcome"
        case .whatsNew(let version):   "whatsNew-\(version)"
        }
    }
}

struct WelcomeSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        OnboardingScaffold(buttonTitle: "Los geht's") {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)

            Text("Willkommen bei Hissi")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: 24) {
                ForEach(AppFeature.welcome) { feature in
                    FeatureRow(feature: feature)
                }
            }
            .padding(.top, 8)
        }
        .onDisappear { OnboardingState.markWelcomeSeen() }
    }
}

// What the app does, in the words the welcome and the about sheet use —
// one short sentence each. The welcome keeps to three (first launch is not
// the moment for a feature list); "Über Hissi" shows all of them, in the
// order of a trip: find, nearby, favorites, then the two ways of knowing
// without opening the app — the passive surfaces and the active live status.
struct AppFeature: Identifiable {
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    var id: String { symbol }

    static let search = AppFeature(
        symbol: "magnifyingglass",
        title: "Stationen finden",
        detail: "Alle Aufzüge einer Station mit Live-Status."
    )
    static let nearby = AppFeature(
        symbol: "location.fill",
        title: "In der Nähe",
        detail: "Stationen mit Aufzügen in der Nähe, inkl. Aufzug-Status."
    )
    static let favorites = AppFeature(
        symbol: "star.fill",
        title: "Favoriten",
        detail: "Deine Aufzüge, alle auf einen Blick."
    )
    static let glanceable = AppFeature(
        symbol: "applewatch",
        title: "Widget, Watch und Siri",
        detail: "Der Status deiner Favoriten auf Homescreen, Sperrbildschirm, Uhr und per Kurzbefehl."
    )
    static let liveStatus = AppFeature(
        symbol: "bell.badge",
        title: "Live-Status",
        detail: "Meldet sich unterwegs, wenn ein Favorit ausfällt oder wieder läuft."
    )

    static let welcome: [AppFeature] = [search, favorites, glanceable]
    static let all: [AppFeature] = [search, nearby, favorites, glanceable, liveStatus]
}

struct WhatsNewSheet: View {
    let version: String

    var body: some View {
        OnboardingScaffold(buttonTitle: "Weiter") {
            Text("Was ist neu")
                .font(.largeTitle.bold())
            Text(verbatim: version)
                .font(.subheadline)
                .foregroundStyle(Color.hissiTextSecondary)

            VStack(alignment: .leading, spacing: 24) {
                notes
            }
            .padding(.top, 8)
        }
        .onDisappear { OnboardingState.markWhatsNewSeen(version) }
    }

    // Curated per release; versions listed here must appear in
    // WelcomeGate.curatedVersions, or the sheet never shows. 1.0 has none —
    // the welcome says what the app does. Four rows at most: this is a
    // sheet in the way of the favorites, not release notes.
    @ViewBuilder
    private var notes: some View {
        switch version {
        case "1.1.0":
            FeatureRow(
                symbol: "location.fill",
                title: "Mehr Stationen in der Nähe",
                detail: "Auch Stationen, deren Aufzüge ohne Standort gemeldet werden, erscheinen jetzt in der Nähe – zum Beispiel U Klosterstraße."
            )
            FeatureRow(
                symbol: "square.grid.2x2",
                title: "Widgets zeigen nur Störungen",
                detail: "Widgets und Live-Status listen nur Aufzüge, die nicht in Betrieb sind. Läuft alles, zeigen sie das Hissi-Zeichen."
            )
            FeatureRow(
                symbol: "sparkles",
                title: "Aufgeräumte Oberfläche",
                detail: "Live-Status hinter der Glocke, mehr Platz für deine Favoritenliste, ein größerer Knopf für Stationen in der Nähe und klarere Hinweise."
            )
            FeatureRow(
                symbol: "accessibility",
                title: "Besser lesbar",
                detail: "Höhere Kontraste, mehr Platz für große Schrift und keine Kamerafahrt bei reduzierter Bewegung."
            )
        case "1.2.0":
            FeatureRow(
                symbol: "speaker.wave.2.fill",
                title: "Rückmeldung für VoiceOver",
                detail: "Nach dem Aktualisieren sagt VoiceOver an, ob sich etwas geändert hat. Fällt ein Aufzug aus oder geht er wieder, hörst du es, solange Hissi offen ist."
            )
        case "1.3.0":
            FeatureRow(
                symbol: "rectangle.split.2x1",
                title: "Liste und Details nebeneinander",
                detail: "Auf iPad, Mac und dem aufgeklappten iPhone Duo stehen deine Aufzüge und ihre Details nebeneinander."
            )
            FeatureRow(
                symbol: "location",
                title: "In der Nähe in der Symbolleiste",
                detail: "Stationen in der Nähe öffnest du jetzt über das Standortsymbol neben der Glocke."
            )
        case "1.4.0":
            FeatureRow(
                symbol: "map",
                title: "DB-Aufzüge in ganz Deutschland",
                detail: "Hissi kennt jetzt auch die Aufzüge der Deutschen Bahn an Bahnhöfen außerhalb von Berlin und Brandenburg. Suchergebnisse sind nach Bundesland sortiert."
            )
        case "1.5.0":
            // Disruptions first — in the list and in these notes; the data
            // update is the footnote.
            FeatureRow(
                symbol: "arrow.up.arrow.down",
                title: "Störungen zuerst",
                detail: "Aufzüge außer Betrieb stehen in deinen Favoriten jetzt oben. Die bisherige Reihenfolge findest du im Sortieren-Menü."
            )
            FeatureRow(
                symbol: "clock",
                title: "Wie lange schon",
                detail: "Gestörte Aufzüge zeigen, seit wann sie außer Betrieb sind – auch in Widgets und im Live-Status."
            )
            FeatureRow(
                symbol: "text.bubble",
                title: "Grund der Störung",
                detail: "Bei deinen Favoriten steht jetzt zuverlässig dabei, warum ein Aufzug außer Betrieb ist."
            )
            FeatureRow(
                symbol: "arrow.triangle.2.circlepath",
                title: "Aktualisierte Aufzugsdaten",
                detail: "Einige Aufzüge haben genauere Beschreibungen, zum Beispiel mit Straßenname und Fahrtrichtung."
            )
        case "1.6.0":
            // What both the list and the glanceable surfaces now get right: no
            // old status passes for current.
            FeatureRow(
                symbol: "clock.arrow.circlepath",
                title: "Letzter Stand bleibt",
                detail: "Scheitert eine Aktualisierung, behalten deine Favoriten ihren letzten Status. Ein Hinweis sagt, wie alt er ist."
            )
            FeatureRow(
                symbol: "square.grid.2x2",
                title: "Kein alter Status in Widgets",
                detail: "Widgets zeigen einen Status höchstens zwei Stunden ohne neue Prüfung. Danach steht dort „unbekannt“."
            )
            FeatureRow(
                symbol: "location",
                title: "Alle Stationen in der Nähe",
                detail: "Das Widget „In der Nähe“ zeigt jetzt die nächsten Stationen mit ihrem Status, auch wenn alle Aufzüge laufen."
            )
            FeatureRow(
                symbol: "bell.badge",
                title: "Live-Status endet pünktlich",
                detail: "Der Live-Status zeigt zur Endzeit „Beendet“. Ist er nicht mehr aktuell, steht das jetzt auch in der Dynamic Island."
            )
        case "1.7.0":
            // The accessibility release: the new way around the app first,
            // then what makes it easier to use; CarPlay, for the fewest, last.
            FeatureRow(
                symbol: "magnifyingglass",
                title: "Suche und Nähe mit eigener Ansicht",
                detail: "Die Suche und „In deiner Nähe“ haben jetzt je eine eigene Ansicht. Der Pfeil oben links bringt dich zurück zu deinen Favoriten."
            )
            FeatureRow(
                symbol: "arrow.up.arrow.down",
                title: "Reihenfolge und Rückgängig",
                detail: "Über „Sortieren“ und „Reihenfolge ändern“ verschiebst du Favoriten mit Pfeilen. Einen entfernten Favoriten holst du über „Rückgängig“ zurück."
            )
            FeatureRow(
                symbol: "textformat.size",
                title: "Mehr Kontrast, große Schrift",
                detail: "Status und Nebentexte haben mehr Kontrast. Bei sehr großer Schrift stapeln sich Zeilen, statt abgeschnitten zu werden."
            )
            FeatureRow(
                symbol: "exclamationmark.bubble",
                title: "Barriere melden",
                detail: "Unter „Über Hissi“ meldest du Probleme direkt an uns, auf GitHub oder per E-Mail."
            )
            FeatureRow(
                symbol: "car",
                title: "Hissi in CarPlay",
                detail: "Im Auto siehst du deine Stationen und den Status ihrer Aufzüge."
            )
        case "1.8.0":
            // What the detail gained first, the rating last. The alerts row
            // joins them only if the toggle is on in the release
            // (a11yland/Hissi#40, step 2).
            FeatureRow(
                symbol: "clock.arrow.circlepath",
                title: "Wie zuverlässig ist ein Aufzug?",
                detail: "Die Detailansicht zeigt, wie oft ein Aufzug in den letzten 90 Tagen gestört war und wie lange."
            )
            FeatureRow(
                symbol: "star.bubble",
                title: "Bewertung im App Store",
                detail: "Unter „Über Hissi“ findest du jetzt „Hissi bewerten“. Eine Bewertung hilft anderen, die App zu finden."
            )
        default:
            EmptyView()
        }
    }
}

// Shared shape: scrollable centered content, filled action button pinned to
// the bottom within thumb reach. Internal: the about sheet uses it too.
struct OnboardingScaffold<Content: View>: View {
    let buttonTitle: LocalizedStringKey
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 12) {
                    content
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.top, 48)
                .padding(.bottom, 24)
            }

            Button {
                dismiss()
            } label: {
                Text(buttonTitle)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .prominentButtonLabel()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.hissiBackground)
    }
}

struct FeatureRow: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    // The icon is .title2, so its column grows with the text size — fixed at
    // 36 pt it overflows into the title at the largest accessibility sizes.
    @ScaledMetric(relativeTo: .title2) private var iconWidth: CGFloat = 36

    init(symbol: String, title: LocalizedStringKey, detail: LocalizedStringKey) {
        self.symbol = symbol
        self.title = title
        self.detail = detail
    }

    init(feature: AppFeature) {
        self.init(symbol: feature.symbol, title: feature.title, detail: feature.detail)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: iconWidth)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Color.hissiTextSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Welcome") {
    WelcomeSheet()
}

#Preview("Was ist neu") {
    WhatsNewSheet(version: "1.1.0")
}
