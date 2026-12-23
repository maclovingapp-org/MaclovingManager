import AppKit
import SwiftUI
import Testing

/// WCAG contrast for the window's text colours on the surfaces they sit on, light and dark, with and without
/// Increase Contrast. Translucent surfaces are composited over the aura first, at its plainest and at the centre of
/// its strongest glow.
@Suite(.serialized) struct Contrast {
    typealias RGB = (r: Double, g: Double, b: Double)

    enum Look: CaseIterable { case light, dark, highLight, highDark }

    private func components(_ color: Color, _ look: Look) -> (RGB, alpha: Double) {
        var result: (RGB, alpha: Double) = ((0, 0, 0), 0)
        Palette.increaseContrast = look == .highLight || look == .highDark
        defer { Palette.increaseContrast = nil }
        NSAppearance(named: look == .dark || look == .highDark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
            let c = NSColor(color).usingColorSpace(.sRGB)!
            result = ((c.redComponent, c.greenComponent, c.blueComponent), c.alphaComponent)
        }
        return result
    }

    /// The welcome pages' panel is the kit's: near white, or a lifted grey in dark mode.
    @Test(arguments: Look.allCases) func welcomePages(_ look: Look) {
        let dark = look == .dark || look == .highDark
        let panel = [dark ? Color(white: 0.17) : Color(white: 0.93), dark ? Color.white.opacity(0.06) : Color.white.opacity(0.72)]
        #expect(ratio(Palette.welcomeIcon, on: panel, look) >= 3)
        #expect(ratio(Palette.secondaryText, on: panel, look) >= 4.5)
        #expect(ratio(Palette.success, on: panel, look) >= 4.5)
        #expect(ratio(Palette.failure, on: panel, look) >= 4.5)
    }

    /// The colour left after drawing `layers` over each other, bottom first.
    private func flatten(_ layers: [Color], _ appearance: Look) -> RGB {
        layers.reduce((0, 0, 0)) { under, layer in
            let (c, a) = components(layer, appearance)
            return (c.r * a + under.r * (1 - a), c.g * a + under.g * (1 - a), c.b * a + under.b * (1 - a))
        }
    }

    private func luminance(_ c: RGB) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    private func ratio(_ text: Color, on layers: [Color], _ appearance: Look) -> Double {
        let a = luminance(flatten(layers + [text], appearance)), b = luminance(flatten(layers, appearance))
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// Every surface inside the content card that holds text.
    private var surfaces: [(String, [Color])] {
        let auras: [(String, [Color])] = [
            ("plain", [Palette.auraBase]),
            ("glow A", [Palette.auraBase, Palette.auraGlowA]),
            ("glow B", [Palette.auraBase, Palette.auraGlowB]),
        ]
        return auras.flatMap { name, aura in
            let page = aura + [Palette.container]
            return [("page, \(name)", page), ("card, \(name)", page + [Palette.card]),
                    ("panel, \(name)", page + [Palette.panelFill]), ("hovered row, \(name)", page + [Palette.hoverFill])]
        } + [("popup", [Palette.popup])]
    }

    @Test(arguments: Look.allCases)
    func supportingTextLinksAndStatus(_ appearance: Look) {
        let texts = [("secondary", Palette.secondaryText), ("link", Palette.link), ("eyebrow", Palette.eyebrow),
                     ("success", Palette.success), ("failure", Palette.failure)]
            + Palette.folderTones.indices.map { ("folder \($0)", Palette.folderText($0)) }
        for (name, layers) in surfaces {
            for (text, color) in texts {
                let value = ratio(color, on: layers, appearance)
                #expect(value >= 4.5, "\(text) on \(name) is \(value):1")
            }
        }
        // The search field only holds supporting text.
        for glow in [Palette.auraGlowA, Palette.auraGlowB] {
            #expect(ratio(Palette.secondaryText, on: [Palette.auraBase, glow, Palette.container, Palette.fieldFill], appearance) >= 4.5)
        }
    }

    @Test(arguments: Look.allCases)
    func buttonsAndBadges(_ appearance: Look) {
        for (_, layers) in surfaces {
            #expect(ratio(.white, on: layers + [Palette.accentFill], appearance) >= 4.5)
            #expect(ratio(Palette.accentSoftText, on: layers + [Palette.accentSoft], appearance) >= 4.5)
            #expect(ratio(Palette.neutralText, on: layers + [Palette.neutralFill], appearance) >= 4.5)
        }
        #expect(ratio(Palette.onWhiteBlue, on: [.white], appearance) >= 4.5)
    }

    @Test func storyAndFolders() {
        for stop in [Palette.storyTop, Palette.storyBottom] {
            #expect(ratio(Palette.storyEyebrow, on: [stop], Look.light) >= 4.5)
            #expect(ratio(Palette.storySecondary, on: [stop], Look.light) >= 4.5)
        }
        for tone in Palette.folderTones {
            // Folder names are 24 pt and up; the count badge is small.
            #expect(ratio(.white, on: [tone.top], Look.light) >= 3)
            #expect(ratio(.white, on: [tone.bottom, .black.opacity(0.22)], Look.light) >= 4.5)
        }
    }

    @Test func increaseContrastIsStronger() {
        let page = [Palette.auraBase, Palette.container]
        #expect(ratio(Palette.secondaryText, on: page, Look.highLight) > ratio(Palette.secondaryText, on: page, Look.light))
        #expect(ratio(Palette.secondaryText, on: page, Look.highDark) > ratio(Palette.secondaryText, on: page, Look.dark))
        for appearance in [Look.highLight, Look.highDark] {
            #expect(ratio(Palette.hairline, on: page, appearance) >= 3)
            #expect(ratio(Palette.cardBorder, on: page, appearance) >= 3)
        }
    }
}

@Suite struct ReleaseNotes {
    private func app(_ summary: String?) -> CatalogApp {
        CatalogApp(slug: "chatbase", name: "ChatBase", tagline: "", icon: nil, status: "published", pageUrl: "",
                   categorySlug: nil, release: .init(id: "r", version: "1.0.2", sizeBytes: 1, minMacOS: "26.0", publishedAt: 0, summary: summary))
    }

    @Test(arguments: ["ChatBase 1.0.2", "ChatBase v1.0.2", "Version 1.0.2", "1.0.2", " ", ""])
    func nameAndVersionIsNotANote(_ summary: String) { #expect(app(summary).releaseNote == nil) }

    @Test func versionNotesSkipTheTitleLine() {
        let version = AppDetails.Version(version: "1.0.2", publishedAt: 0, summary: "", notes: ["ChatBase 1.0.2", "Fixes sign-in."])
        #expect(version.lines(for: "ChatBase") == ["Fixes sign-in."])
    }

    @Test func realNotesStay() {
        #expect(app("ChatBase 1.0.2 fixes sign-in.").releaseNote == "ChatBase 1.0.2 fixes sign-in.")
        #expect(app("Faster search").releaseNote == "Faster search")
        #expect(app(nil).releaseNote == nil)
    }
}
