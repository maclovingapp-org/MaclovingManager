import AppKit
import SwiftUI

/// Every colour the window uses, by role. The values are the approved store concepts' (owner decision,
/// 2026-11-14, "match exactly"): a light and a dark blue aura behind the window, Macloving blue instead of the
/// system accent, and white raised cards on a translucent white content card. Views use these, never literals.
/// Text colours and the fills that carry text are tuned for legibility (2026-12-19) and checked by
/// `Tests/PaletteTests.swift`: at least 4.5:1 for text, 3:1 for large titles, in light and dark.
enum Palette {
    /// A colour with one value for light mode and one for dark mode, and optionally stronger ones for when
    /// Increase Contrast is on in System Settings.
    static func adaptive(_ light: NSColor, _ dark: NSColor, highContrast: (light: NSColor, dark: NSColor)? = nil) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            if let highContrast, increaseContrast ?? NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast {
                return isDark ? highContrast.dark : highContrast.light
            }
            return isDark ? dark : light
        })
    }

    /// Overrides the system's Increase Contrast setting in tests and review snapshots; nil follows the system.
    /// (An appearance made by name never reports high contrast, so it can't stand in for the setting.)
    nonisolated(unsafe) static var increaseContrast: Bool?

    static func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    // MARK: Text

    /// Supporting text: descriptions, versions, dates, small capitals. A slate that reads clearly at 11 pt, where
    /// the system's secondary grey fell under 4:1 on the card. Main text stays `.primary`.
    static let secondaryText = adaptive(rgb(0x4A5568), rgb(0xC2CCDB), highContrast: (rgb(0x27303F), rgb(0xEEF2F8)))
    /// Links and "See All".
    static let link = adaptive(rgb(0x0A5CC2), rgb(0x9FD3FF), highContrast: (rgb(0x06408F), rgb(0xB5DEFF)))

    // MARK: Window

    /// The aura behind the window: a base colour and two soft glows (`AuraBackground`).
    static let auraBase = adaptive(rgb(0xE8EEF6), rgb(0x0B111C))
    static let auraGlowA = adaptive(rgb(0x22D3EE, 0.55), rgb(0x0EA5E9, 0.35))
    static let auraGlowB = adaptive(rgb(0x3B82F6, 0.35), rgb(0x3B82F6, 0.30))

    /// The content card: translucent white over the aura (dark: a faint lift).
    static let container = adaptive(rgb(0xFFFFFF, 0.86), rgb(0xFFFFFF, 0.035))
    static let containerShadow = adaptive(rgb(0x0F2850, 0.10), rgb(0x000000, 0.0))
    static let containerBorder = adaptive(rgb(0xFFFFFF, 0.9), rgb(0xFFFFFF, 0.08),
                                          highContrast: (rgb(0x0F172A, 0.45), rgb(0xFFFFFF, 0.5)))
    /// The line under the top bar.
    static let barLine = adaptive(rgb(0x0F172A, 0.08), rgb(0xFFFFFF, 0.08), highContrast: (rgb(0x0F172A, 0.4), rgb(0xFFFFFF, 0.45)))
    /// The search field's fill.
    static let fieldFill = adaptive(rgb(0x0F172A, 0.06), rgb(0xFFFFFF, 0.09))
    /// The selected sidebar row.
    static let sidebarSelected = adaptive(rgb(0xFFFFFF, 0.85), rgb(0xFFFFFF, 0.14))

    // MARK: Surfaces

    /// White raised cards (dark: a faint fill with a hairline border).
    static let card = adaptive(rgb(0xFFFFFF), rgb(0xFFFFFF, 0.05))
    static let cardBorder = adaptive(rgb(0x0F172A, 0.05), rgb(0xFFFFFF, 0.09), highContrast: (rgb(0x0F172A, 0.5), rgb(0xFFFFFF, 0.5)))
    static let cardShadow = adaptive(rgb(0x0F172A, 0.06), rgb(0x000000, 0.0))
    /// Quiet panels inside the card (option panels, the details panel, recent updates).
    static let panelFill = adaptive(rgb(0xF3F7FD), rgb(0xFFFFFF, 0.05))
    /// Hover surfaces: sidebar rows, bar buttons, tiles and rows.
    static let hoverFill = adaptive(rgb(0x0F172A, 0.05), rgb(0xFFFFFF, 0.07))
    /// The empty part of a progress ring.
    static let track = adaptive(rgb(0x0F172A, 0.16), rgb(0xFFFFFF, 0.22), highContrast: (rgb(0x0F172A, 0.45), rgb(0xFFFFFF, 0.5)))
    /// The search popup: opaque, so the page never shows through the results.
    static let popup = adaptive(rgb(0xFFFFFF), rgb(0x161C28))
    /// Outlines and hairlines.
    static let hairline = adaptive(rgb(0xD9DFE9), rgb(0xFFFFFF, 0.12), highContrast: (rgb(0x6B7587), rgb(0xFFFFFF, 0.5)))

    // MARK: Blue

    /// Macloving blue: icons, progress, switches, hover outlines. Not behind text: white on it is only 3.65:1.
    static let selection = Color(nsColor: rgb(0x0A84FF))
    static let accent = selection
    /// Macloving blue one step deeper, for fills with white text on them: solid buttons, badges, the selected
    /// search row, the "updates ready" card.
    static let accentFill = adaptive(rgb(0x0070E0), rgb(0x0070E0), highContrast: (rgb(0x0052A8), rgb(0x0052A8)))
    /// Soft buttons (Get, Update): pale blue with deep blue text.
    /// The welcome pages' small icons: lighter in dark mode, where the pages sit on grey instead of navy.
    static let welcomeIcon = adaptive(rgb(0x0070E0), rgb(0x5AB0FF))
    static let accentSoft = adaptive(rgb(0xE0EDFF), rgb(0x7CC4FF, 0.16))
    static let accentSoftText = adaptive(rgb(0x0A4FB0), rgb(0xCDE8FF))
    /// Neutral buttons (Open, Cancel).
    static let neutralFill = adaptive(rgb(0xE6EBF3), rgb(0xFFFFFF, 0.14))
    /// Spelled out, not `.primary`, which turns white inside a selected list row.
    static let neutralText = adaptive(rgb(0x1C2430), rgb(0xFFFFFF))
    /// The small capitals above titles ("COLLECTION", "JUST UPDATED").
    static let eyebrow = adaptive(rgb(0x0A5CC2), rgb(0x9FD3FF), highContrast: (rgb(0x06408F), rgb(0xB5DEFF)))
    /// The blue "updates ready" card's glow.
    static let accentShadow = Color(nsColor: rgb(0x0A84FF, 0.30))

    /// Status, dark enough in light mode to be read as text.
    static let success = adaptive(rgb(0x166D32), rgb(0x86EBA0))
    static let failure = adaptive(rgb(0xC5000F), rgb(0xFFBDB8))

    // MARK: Brand surfaces (the same in light and dark)

    /// The featured story card: deep navy to Macloving blue.
    static let storyTop = Color(nsColor: rgb(0x0B1E3A))
    static let storyBottom = Color(nsColor: rgb(0x123A6B))
    static let storyShadow = Color(nsColor: rgb(0x0B1E3A, 0.25))
    /// The small label above a story's title.
    static let storyEyebrow = Color(nsColor: rgb(0x7DD3FC))
    static let storySecondary = Color(nsColor: rgb(0xCFE3FF))
    /// Text on white buttons that sit on blue.
    static let onWhiteBlue = Color(nsColor: rgb(0x0A4FB0))

    /// Collection folders, as in the concepts: each collection takes the next tone (top and bottom of the folder).
    static let folderTones: [(top: Color, bottom: Color)] = [
        (Color(nsColor: rgb(0x7A7ECF)), Color(nsColor: rgb(0x5B5FB0))),
        (Color(nsColor: rgb(0x3A8BEE)), Color(nsColor: rgb(0x1F6FE0))),
        (Color(nsColor: rgb(0x1C9788)), Color(nsColor: rgb(0x0F766E))),
        (Color(nsColor: rgb(0x6F7C99)), Color(nsColor: rgb(0x475569))),
        (Color(nsColor: rgb(0x4D87F0)), Color(nsColor: rgb(0x3B5BDB))),
    ]

    /// A collection's tone as text ("COLLECTION · 5 APPS"): the folder's deep colour, a pale version in dark mode.
    private static let folderTexts: [Color] = [
        adaptive(rgb(0x5B5FB0), rgb(0xC3C6F5)),
        adaptive(rgb(0x1A5FC4), rgb(0x9FCBFF)),
        adaptive(rgb(0x0F766E), rgb(0x86E3D6)),
        adaptive(rgb(0x475569), rgb(0xC8D1E0)),
        adaptive(rgb(0x3B5BDB), rgb(0xB4CEFF)),
    ]

    static func folderText(_ index: Int) -> Color {
        folderTexts[((index % folderTexts.count) + folderTexts.count) % folderTexts.count]
    }

    static func folderTone(_ index: Int) -> (top: Color, bottom: Color) {
        folderTones[((index % folderTones.count) + folderTones.count) % folderTones.count]
    }
}

/// The window's background: the concepts' aura, a base colour with two soft elliptical glows.
/// Light: cyan low on the right, blue on the left. Dark: sky blue high on the right, blue low on the left.
struct AuraBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack {
                Palette.auraBase
                if scheme == .dark {
                    glow(Palette.auraGlowA, center: CGPoint(x: 0.70, y: 0.20), radii: CGSize(width: 0.45, height: 0.55), w: w, h: h)
                    glow(Palette.auraGlowB, center: CGPoint(x: 0.20, y: 0.90), radii: CGSize(width: 0.40, height: 0.50), w: w, h: h)
                } else {
                    glow(Palette.auraGlowA, center: CGPoint(x: 0.70, y: 0.85), radii: CGSize(width: 0.60, height: 0.70), w: w, h: h)
                    glow(Palette.auraGlowB, center: CGPoint(x: 0.25, y: 0.60), radii: CGSize(width: 0.45, height: 0.55), w: w, h: h)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// A CSS-style `radial-gradient(rx ry at x y, color, transparent 70%)`.
    private func glow(_ color: Color, center: CGPoint, radii: CGSize, w: CGFloat, h: CGFloat) -> some View {
        EllipticalGradient(stops: [.init(color: color, location: 0), .init(color: color.opacity(0), location: 0.7)],
                           center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .frame(width: radii.width * w * 2, height: radii.height * h * 2)
            .position(x: center.x * w, y: center.y * h)
    }
}

extension View {
    /// A white raised card, as in the concepts (dark: a faint fill with a hairline).
    func cardBackground(radius: CGFloat = 18, accent: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            if accent {
                shape.fill(Palette.accentFill).shadow(color: Palette.accentShadow, radius: 12, y: 8)
            } else {
                shape.fill(Palette.card)
                    .overlay(shape.strokeBorder(Palette.cardBorder))
                    .shadow(color: Palette.cardShadow, radius: 1, y: 1)
                    .shadow(color: Palette.cardShadow, radius: 12, y: 8)
            }
        }
    }
}
