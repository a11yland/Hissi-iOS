import SwiftUI

// Subtle banner while the shown results are the instant (possibly stale)
// phase and the live refresh is still pending.
struct RefreshingNotice: View {
    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text("Status wird aktualisiert …")
                .font(.footnote)
                .foregroundStyle(Color.hissiTextSecondary)
                .announceOnAppear("Status wird aktualisiert …")
        }
        .accessibilityIdentifier("statusRefreshBanner")
        .frame(maxWidth: .infinity, alignment: .center)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityElement(children: .combine)
    }
}
