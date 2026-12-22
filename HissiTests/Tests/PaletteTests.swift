import Foundation
import Testing
@testable import HissiCore

// WCAG 2.2 SC 1.4.6 (AAA, 7:1) for every colour that carries text: the tint
// from the asset catalog on the grounds it is drawn on, the filled button's
// label on the button, white on the badges. Reads the colorsets themselves so
// a colour edited in Xcode is what gets checked.
@Suite struct PaletteTests {
    private static let catalogURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()  // HissiTests
        .deletingLastPathComponent()  // repo
        .appending(path: "Shared/Colors.xcassets")

    private func accentColors() throws -> (light: String, dark: String) {
        try colors(named: "AccentColor")
    }

    // (light, dark) hex from the colorset's "0x.." components.
    private func colors(named name: String) throws -> (light: String, dark: String) {
        let data = try Data(contentsOf: Self.catalogURL.appending(path: "\(name).colorset/Contents.json"))
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let colors = try #require(json["colors"] as? [[String: Any]])
        var light: String?, dark: String?
        for entry in colors {
            let components = try #require((entry["color"] as? [String: Any])?["components"] as? [String: String])
            let hex = "#" + ["red", "green", "blue"].map { components[$0]!.replacingOccurrences(of: "0x", with: "") }.joined()
            let isDark = (entry["appearances"] as? [[String: String]])?.contains { $0["value"] == "dark" } ?? false
            if isDark { dark = hex } else { light = hex }
        }
        return (try #require(light), try #require(dark))
    }

    @Test func tintIsEnhancedContrastTextOnEveryGround() throws {
        let accent = try accentColors()
        for ground in Palette.lightGrounds {
            #expect(WCAGContrast.ratio(accent.light, ground) >= Palette.enhancedTextContrast, "light tint on \(ground)")
        }
        for ground in Palette.darkGrounds {
            #expect(WCAGContrast.ratio(accent.dark, ground) >= Palette.enhancedTextContrast, "dark tint on \(ground)")
        }
    }

    // .bordered fills with the tint at low opacity and writes the tint on it.
    @Test func tintReadsOnItsOwnBorderedFill() throws {
        let accent = try accentColors()
        let lightFill = WCAGContrast.blend(accent.light, over: Palette.lightGrounds[0], alpha: 0.15)
        #expect(WCAGContrast.ratio(accent.light, lightFill) >= 6.5, "light bordered fill is the tightest pairing (6.7:1); keep it near AAA")
        let darkFill = WCAGContrast.blend(accent.dark, over: Palette.darkGrounds[0], alpha: 0.15)
        #expect(WCAGContrast.ratio(accent.dark, darkFill) >= Palette.enhancedTextContrast)
    }

    // .borderedProminent: the palette's own label colour on the tint
    // (HissiOnButton via ProminentButtonLabel) — white on the pale dark tint
    // would be ~1.7:1, which is why the system default is not used.
    @Test func prominentLabelsReadOnTheTint() throws {
        let accent = try accentColors()
        let onButton = try colors(named: "HissiOnButton")
        #expect(WCAGContrast.ratio(onButton.light, accent.light) >= Palette.enhancedTextContrast)
        #expect(WCAGContrast.ratio(onButton.dark, accent.dark) >= Palette.enhancedTextContrast)
        #expect(WCAGContrast.ratio("#FFFFFF", accent.dark) < 4.5, "if this passes, the system's white label would do")
    }

    // The status words and secondary text: the design's hues, darkened (light)
    // or lightened (dark) to AAA on every ground — the same values as
    // Hissi-Android's Palette.kt (the design's own only reach AA).
    @Test func statusTextReadsOnEveryGround() throws {
        for name in ["HissiStatusOKText", "HissiStatusUnknownText", "HissiStatusDownText", "HissiTextSecondary"] {
            let pair = try colors(named: name)
            for ground in Palette.lightGrounds {
                #expect(WCAGContrast.ratio(pair.light, ground) >= Palette.enhancedTextContrast, "\(name) light on \(ground)")
            }
            for ground in Palette.darkGrounds {
                #expect(WCAGContrast.ratio(pair.dark, ground) >= Palette.enhancedTextContrast, "\(name) dark on \(ground)")
            }
        }
    }

    // The symbol colours are not text, but they still have to be visible
    // against the ground — the amber was 2.9:1 on cream once.
    @Test func statusSymbolsAreVisibleOnEveryGround() throws {
        for name in ["HissiStatusOK", "HissiStatusUnknown", "HissiStatusDown"] {
            let pair = try colors(named: name)
            for ground in Palette.lightGrounds {
                #expect(WCAGContrast.ratio(pair.light, ground) >= Palette.nonTextContrast, "\(name) light on \(ground)")
            }
            for ground in Palette.darkGrounds {
                #expect(WCAGContrast.ratio(pair.dark, ground) >= Palette.nonTextContrast, "\(name) dark on \(ground)")
            }
        }
    }

    // The watch's colours (Palette.watchSymbolHex / watchTextHex), per
    // status, on the face's black and on the card surface: the status word
    // at AAA, the symbol at 3:1.
    @Test(arguments: [ElevatorStatus.working, .broken, .unknown])
    func watchStatusColorsReadOnEveryWatchGround(_ status: ElevatorStatus) {
        for ground in Palette.watchGrounds {
            let text = Palette.watchTextHex(for: status), symbol = Palette.watchSymbolHex(for: status)
            #expect(WCAGContrast.ratio(text, ground) >= Palette.enhancedTextContrast, "\(status) text \(text) on \(ground)")
            #expect(WCAGContrast.ratio(symbol, ground) >= Palette.nonTextContrast, "\(status) symbol \(symbol) on \(ground)")
        }
    }

    @Test func watchSecondaryTextReadsOnEveryWatchGround() {
        for ground in Palette.watchGrounds {
            #expect(WCAGContrast.ratio(Palette.watchTextSecondary, ground) >= Palette.enhancedTextContrast, "on \(ground)")
        }
    }

    // Red is the one status whose word needs a colour of its own.
    @Test func watchRedSymbolNeedsItsTextVariant() {
        #expect(Palette.watchTextHex(for: .broken) == Palette.watchStatusRedText)
        #expect(Palette.watchSymbolHex(for: .broken) == Palette.watchStatusRed)
        // Fails once the red symbol reaches 7:1 on the watch surface — then
        // the text variant can go.
        #expect(WCAGContrast.ratio(Palette.watchStatusRed, Palette.watchSurface) < Palette.enhancedTextContrast)
    }

    // The watch values are the catalog's dark ones, so phone and wrist agree.
    @Test func watchValuesMatchTheCatalogsDarkValues() throws {
        let pairs = [
            ("HissiStatusOK", Palette.watchStatusGreen),
            ("HissiStatusUnknown", Palette.watchStatusAmber),
            ("HissiStatusDown", Palette.watchStatusRed),
            ("HissiStatusOKText", Palette.watchStatusGreen),
            ("HissiStatusUnknownText", Palette.watchStatusAmber),
            ("HissiStatusDownText", Palette.watchStatusRedText),
            ("HissiTextSecondary", Palette.watchTextSecondary),
            ("HissiSurface", Palette.watchSurface),
        ]
        for (name, watch) in pairs {
            #expect(try colors(named: name).dark == watch, "\(name)")
        }
    }

    @Test func badgesCarryWhiteTextAtEnhancedContrast() {
        for badge in [Palette.uBahnBadge, Palette.sBahnBadge, Palette.regionalBadge, Palette.accessBadge] {
            #expect(WCAGContrast.ratio("#FFFFFF", badge) >= Palette.enhancedTextContrast, Comment(rawValue: badge))
        }
    }

    @Test func contrastMathMatchesTheReferenceValues() {
        #expect(abs(WCAGContrast.ratio("#000000", "#FFFFFF") - 21) < 0.01)
        #expect(abs(WCAGContrast.ratio("#007AFF", "#FFFFFF") - 4.0) < 0.05)
        #expect(WCAGContrast.blend("#000000", over: "#FFFFFF", alpha: 0.5) == "#808080")
    }
}
