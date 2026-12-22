import SwiftUI

// The one colour set of both watch targets — the watch app and its
// complications. Shared/ compiles into all four targets; the guard keeps
// these out of the phone's, which use the catalog's light/dark pairs. The
// values and the status → colour mapping are pure and tested in
// Shared/Palette.swift (PaletteTests); this only turns them into Colors.
#if os(watchOS)
extension Color {
    static let watchStatusAmber = Color(hex: Palette.watchStatusAmber)
    static let watchSurface = Color(hex: Palette.watchSurface)
    static let watchTextSecondary = Color(hex: Palette.watchTextSecondary)
}

extension ElevatorStatus {
    // For the status symbol (3:1 non-text contrast).
    var watchSymbolColor: Color { Color(hex: Palette.watchSymbolHex(for: self)) }

    // For the status word (7:1).
    var watchTextColor: Color { Color(hex: Palette.watchTextHex(for: self)) }
}
#endif
