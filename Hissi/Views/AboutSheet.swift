import SwiftUI

// "Über Hissi", behind the toolbar logo. Not an onboarding moment but a
// reference screen, so it is a sectioned list rather than the welcome's
// scaffold: nothing sits below the fold behind a pinned button, and the
// data attribution — required by accessibility.cloud's terms and the
// station data's CC BY licenses, and since
// the favorites footer dropped its links the one place that carries it —
// has a section of its own instead of a paragraph the close button hides.
struct AboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    // The standing alerts' test log, loaded when the sheet appears (TestFlight
    // with the toggle on only).
    @State private var alertLog = AlertLog()

    private var shortVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    private var build: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    }

    private var version: String {
        let short = shortVersion ?? "", build = build ?? ""
        return build.isEmpty ? short : "\(short) (\(build))"
    }

    // The language the app runs in, for links to localized pages.
    private var language: String? { Bundle.main.preferredLocalizations.first }

    // Prefilled into the barrier report: the device category and model
    // ("iPhone (iPhone17,3)", which tells the display size), never the
    // device's name. Like Android's manufacturer and model.
    private var appInfo: String {
        let device = UIDevice.current
        return FeedbackLinks.appInfo(
            version: shortVersion,
            build: build,
            model: Self.modelIdentifier.map { "\(device.model) (\($0))" } ?? device.model,
            osName: device.systemName,
            osVersion: device.systemVersion
        )
    }

    // The hardware model ("iPhone17,3"); the simulator reports its CPU
    // architecture instead, so it names the simulated model from the
    // environment. Nil when neither looks like a model.
    private static let modelIdentifier: String? = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        let machine = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return machine.contains(",") ? machine : nil
    }()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    header
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                }

                Section("Funktionen") {
                    ForEach(AppFeature.all) { feature in
                        FeatureRow(feature: feature)
                            .padding(.vertical, 4)
                    }
                }
                .hissiRows()

                // Right below the features, not at the bottom: the people a
                // barrier hits hardest are the ones who must find this. The
                // GitHub issue form, in the app's language, sets the a11y
                // label for everyone (maintainers add iOS) and comes with app,
                // device and system filled in; the support page carries the
                // e-mail address for everyone without a GitHub account
                // (a11yland/Hissi#10).
                Section("Feedback") {
                    Text("Etwas funktioniert nicht oder ist für dich nicht barrierefrei? Melde es auf GitHub (Konto nötig) oder schreib eine E-Mail – die Adresse steht auf der Support-Seite.")
                        .font(.subheadline)
                        .foregroundStyle(Color.hissiTextSecondary)
                    LinkRow(title: "Barriere melden", destination: FeedbackLinks.reportBarrier(language: language, appInfo: appInfo))
                    LinkRow(title: "Support und Kontakt", destination: FeedbackLinks.support(language: language))
                }
                .hissiRows()

                Section("Daten") {
                    Text("Die Aufzugsdaten stammen von accessibility.cloud, einem Projekt des gemeinnützigen Sozialhelden e.V.")
                        .font(.subheadline)
                        .foregroundStyle(Color.hissiTextSecondary)
                    LinkRow(title: "accessibility.cloud", destination: AttributionLinks.accessibilityCloud)
                    LinkRow(title: "Sozialhelden e.V.", destination: AttributionLinks.sozialhelden)
                    Text("Stationsnamen und -orte stammen von DELFI e.V. über gtfs.de (CC BY 4.0) und von der VBB Verkehrsverbund Berlin-Brandenburg GmbH (CC BY).")
                        .font(.subheadline)
                        .foregroundStyle(Color.hissiTextSecondary)
                    LinkRow(title: "gtfs.de", destination: AttributionLinks.gtfsDE)
                    LinkRow(title: "VBB", destination: AttributionLinks.vbb)
                    LinkRow(title: "Lizenz CC BY 4.0", destination: AttributionLinks.ccBy4)
                }
                .hissiRows()

                Section("Datenschutz") {
                    Text("Hissi braucht kein Konto und sammelt keine Daten. Favoriten liegen auf deinem Gerät und in deiner iCloud, dein Standort verlässt das Gerät nicht.")
                        .font(.subheadline)
                        .foregroundStyle(Color.hissiTextSecondary)
                }
                .hissiRows()

                Section {
                    LabeledContent("Version", value: version)
                }
                .hissiRows()

                if FeatureToggle.standingAlerts {
                    Section("Alarm-Protokoll") {
                        Text(alertLogSummary)
                            .font(.subheadline)
                            .foregroundStyle(Color.hissiTextSecondary)
                        ShareLink("Protokoll teilen", item: alertLog.text)
                    }
                    .hissiRows()
                }
            }
            .hissiList()
            .onAppear { alertLog = AlertLogStore.load() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.hissiBackground)
    }

    // Runs, alerts and the median delay of the release question (AlertLog).
    private var alertLogSummary: String {
        let runs = alertLog.runs.count
        let alerts = alertLog.alerts.count
        // In words without a median: VoiceOver reads a dash as "Strich".
        guard let median = alertLog.summary().medianDelay else {
            return String(localized: "\(runs) Läufe, \(alerts) Alarme, noch kein Median")
        }
        return String(localized: "\(runs) Läufe, \(alerts) Alarme, Median \(Int(median / 60)) min")
    }

    // Icon, name and tagline — the sheet's title, one VoiceOver element and
    // a heading, so the navigation bar can stay empty.
    private var header: some View {
        HStack(spacing: 16) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Hissi")
                    .font(.largeTitle.bold())
                Text("Aufzugstatus für Berlin, Brandenburg und Bahnhöfe der Deutschen Bahn")
                    .font(.subheadline)
                    .foregroundStyle(Color.hissiTextSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// A list row that opens a web page: title left, an outward arrow right so
// the row says it leaves the app.
private struct LinkRow: View {
    let title: LocalizedStringKey
    let destination: URL

    var body: some View {
        Link(destination: destination) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.hissiTextSecondary)
                    .accessibilityHidden(true)
            }
        }
    }
}

// What the data attribution points to — one place for the URLs. The
// elevators come from accessibility.cloud; the station names and locations
// in the bundled seed from DELFI e.V. (via gtfs.de, CC BY 4.0) and the VBB
// (CC BY), whose licenses require naming them (see
// scripts/generate-seed-catalog.py).
enum AttributionLinks {
    static let accessibilityCloud = URL(string: "https://transit.accessibility.cloud")!
    static let sozialhelden = URL(string: "https://sozialhelden.de")!
    static let gtfsDE = URL(string: "https://gtfs.de")!
    static let vbb = URL(string: "https://www.vbb.de")!
    static let ccBy4 = URL(string: "https://creativecommons.org/licenses/by/4.0/")!
}

#Preview("Über Hissi") {
    AboutSheet()
}
