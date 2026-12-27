import SwiftUI

// "Bisherige Störungen" in the elevator detail (FR27, a11yland/Hissi#39). The
// caller leaves the section out while the history loads, offline and after a
// failed request; `.nothing` (unknown only) leaves it out here.
//
// Screen readers: the title is a heading, the summary one element, each
// disruption one element with its full sentence. The five newest show; the
// rest expand in place behind "Alle anzeigen", which then reads "Weniger
// anzeigen": the button stays, so the focus stays on it.
struct DisruptionHistorySection: View {
    let display: DisruptionHistory.Display

    @State private var showsAll = false
    private static let initialCount = 5

    var body: some View {
        switch display {
        case .nothing:
            EmptyView()
        case .clear:
            Section {
                Text(DisruptionHistory.clearText())
            } header: {
                heading
            }
            .hissiRows()
        case .disruptions(let summary):
            let shown = showsAll ? summary.disruptions : Array(summary.disruptions.prefix(Self.initialCount))
            Section {
                Text(DisruptionHistory.summaryText(summary))
                ForEach(shown, id: \.self) { disruption in
                    Text(DisruptionHistory.rowText(disruption))
                }
                if summary.count > Self.initialCount {
                    Button {
                        showsAll.toggle()
                    } label: {
                        // The whole label row is the hit area: at least 44 pt tall.
                        // Two Texts, not one with a ternary: each literal
                        // is a localization key for certain.
                        (showsAll ? Text("Weniger anzeigen") : Text("Alle anzeigen"))
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                heading
            }
            .hissiRows()
        }
    }

    private var heading: some View {
        Text("Bisherige Störungen")
            .accessibilityAddTraits(.isHeader)
    }
}
