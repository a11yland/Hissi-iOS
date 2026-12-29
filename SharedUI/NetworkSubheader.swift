import SwiftUI

// Subheader row separating the networks inside an S+U station's card
// (search results and station view).
struct NetworkSubheader: View {
    let network: TransitNetwork

    var body: some View {
        HStack(spacing: 6) {
            if let badge = network.badge {
                Text(badge)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(network.color, in: RoundedRectangle(cornerRadius: 3))
                    .accessibilityHidden(true)
            }
            Text(network.label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.hissiTextSecondary)
        }
        .listRowSeparator(.hidden, edges: .top)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(network.spokenName ?? network.label)
        .accessibilityAddTraits(.isHeader)
    }
}

extension TransitNetwork {
    var badge: String? {
        switch self {
        case .uBahn:    "U"
        case .sBahn:    "S"
        case .regional: "R"
        case .access:   nil
        }
    }

    // White letter on this — AAA pairs, see Palette.
    var color: Color {
        switch self {
        case .uBahn:    Color(hex: Palette.uBahnBadge)
        case .sBahn:    Color(hex: Palette.sBahnBadge)
        case .regional: Color(hex: Palette.regionalBadge)
        case .access:   Color(hex: Palette.accessBadge)
        }
    }

    // Speakable network name for VoiceOver/Voice Control; nil = use the label.
    var spokenName: String? {
        switch self {
        case .uBahn:    "U-Bahn"
        case .sBahn:    "S-Bahn"
        case .regional: String(localized: "Regionalbahn")
        case .access:   String(localized: "Zugang")
        }
    }
}
