import CoreText
import SwiftUI

/// The approved store concepts' type (owner decision, 2026-11-14): Instrument Serif for titles, Inter for
/// everything else. Both are OFL fonts that ship in the app (Resources/Fonts, licences alongside) and are
/// registered for this process only at launch.
enum Typography {
    static let sans = "Inter"
    static let serif = "InstrumentSerif-Regular"
    /// Titles in text styles are drawn larger than the system's sizes, as in the concepts (a 22 pt title becomes
    /// 30 pt), with the concepts' -0.02em tracking.
    static let serifScale: CGFloat = 1.36
    static let serifTracking: CGFloat = -0.02

    static func register() {
        let urls = ["Inter", "InstrumentSerif-Regular"].compactMap { Bundle.main.url(forResource: $0, withExtension: "ttf") }
        CTFontManagerRegisterFontURLs(urls as CFArray, .process, true, nil)
    }

    /// macOS's point sizes and weights for each text style, so custom fonts keep the system's hierarchy and
    /// still scale with the text size setting (`relativeTo:`).
    static func metrics(_ style: Font.TextStyle) -> (size: CGFloat, weight: Font.Weight) {
        switch style {
        case .largeTitle: return (26, .regular)
        case .title: return (22, .regular)
        case .title2: return (17, .regular)
        case .title3: return (15, .regular)
        case .headline: return (13, .semibold)
        case .subheadline: return (11, .regular)
        case .callout: return (12, .regular)
        // 11 pt is the smallest text anywhere in the app.
        case .footnote, .caption, .caption2: return (11, .regular)
        default: return (13, .regular)
        }
    }
}

extension Font {
    /// Inter at a text style's size and weight.
    static func app(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> Font {
        let metrics = Typography.metrics(style)
        return .custom(Typography.sans, size: metrics.size, relativeTo: style).weight(weight ?? metrics.weight)
    }

    /// Instrument Serif at a text style's size, drawn larger as in the concepts. Use `displayFont` on views
    /// so the tracking comes with it.
    static func display(_ style: Font.TextStyle) -> Font {
        .custom(Typography.serif, size: Typography.metrics(style).size * Typography.serifScale, relativeTo: style)
    }
}

extension View {
    /// A title in Instrument Serif with the concepts' tracking.
    func displayFont(_ style: Font.TextStyle) -> some View {
        font(.display(style))
            .tracking(Typography.metrics(style).size * Typography.serifScale * Typography.serifTracking)
    }

    /// A large title in Instrument Serif at an exact size (page titles, story titles), scaling with the text size
    /// setting like `.largeTitle`.
    func displayFont(size: CGFloat) -> some View {
        font(.custom(Typography.serif, size: size, relativeTo: .largeTitle))
            .tracking(size * Typography.serifTracking)
    }
}
