import SwiftUI

// One suggestion: station, its lifts' verdict, distance. Sorted by distance
// only — the status is what the row says, never where it sits, so a landing
// refresh can't reshuffle the list under the user's finger.
struct NearbyStationRow: View {
    let station: NearbyStations.Station

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "tram")
                .font(.subheadline)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(station.name)
                    .font(.subheadline)
                    .lineLimit(2)

                HStack(spacing: 4) {
                    // Shape carries the status, colour only reinforces it.
                    Image(systemName: station.status.symbolName)
                        .font(.caption2)
                        .contentTransition(.symbolEffect(.replace))
                        .animation(.default, value: station.status)
                        .foregroundStyle(station.status.symbolColor)
                        .accessibilityHidden(true)
                    Text(station.statusLabel)
                        .font(.caption)
                        .lineLimit(2)
                }
                .foregroundStyle(station.status.textColor)
            }

            Spacer()

            Text(distanceLabel(station.distanceMeters))
                .font(.footnote)
                .foregroundStyle(Color.hissiTextSecondary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    // "350 m" / "1,2 km", localized.
    private func distanceLabel(_ meters: Double) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }
}
