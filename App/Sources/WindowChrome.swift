import AppKit
import SwiftUI

/// The Macloving main-window profile: a translucent frame (sidebar and margins), one opaque rounded content card,
/// and plain controls in the top bar. Numbers are the owner's window guide; change them here, not in
/// the views that use them.
enum WindowMetrics {
    static let sidebarWidth: CGFloat = 228
    /// Space for the traffic lights above the sidebar's first item.
    static let sidebarTop: CGFloat = 46
    static let sidebarInset: CGFloat = 12
    static let containerMargin: CGFloat = 10
    static let containerRadius: CGFloat = 18
    static let barControlHeight: CGFloat = 36
    static let barSpacing: CGFloat = 10
    static let barInsetSide: CGFloat = 14
    /// Sidebar rows: 13 pt label, 14 pt symbol in an 18 pt column, 8 pt gap, 28 pt row, 8 pt corners.
    static let rowHeight: CGFloat = 28
    static let rowRadius: CGFloat = 8
    static let rowPadding: CGFloat = 8
    static let iconColumn: CGFloat = 18
    static let iconSize: CGFloat = 14
    static let iconGap: CGFloat = 8
    static let groupGap: CGFloat = 10
}

/// The bar at the top of the card: plain controls 10 pt apart, with a hairline under them.
struct TopBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: WindowMetrics.barSpacing) { content }
            .padding(.horizontal, WindowMetrics.barInsetSide)
            .frame(height: 56)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.barLine).frame(height: 1) }
    }
}

/// Related bar buttons, 2 pt apart.
struct BarGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 2) { content }
            .frame(height: WindowMetrics.barControlHeight)
    }
}

/// A button in the bar: 30 pt, with a quiet rounded fill under the pointer.
struct BarButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(.body, weight: .medium))
            .padding(.horizontal, 8)
            .frame(minWidth: 30, minHeight: 30)
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.35)
            .background(isHovered && isEnabled ? Palette.hoverFill : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .hoverAnimation(isHovered)
            .pressAnimation(configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onHover { isHovered = $0 }
    }
}

/// An icon-only bar button: the symbol, a tooltip and an accessibility label.
struct BarIconButton: View {
    let title: String
    let symbol: String
    /// Shown in the tooltip; the shortcut itself belongs to the menu bar item (`NavigationCommands`).
    var shortcut: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
        }
        .buttonStyle(BarButtonStyle())
        .help(shortcut.map { "\(title) (\($0))" } ?? title)
        .accessibilityLabel(title)
    }
}

/// The search control in the bar: looks like a field, opens the search popup (also ⌘F and ⌘K).
struct BarSearchButton: View {
    @EnvironmentObject private var navigator: Navigator

    var body: some View {
        Button {
            navigator.openSearch()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityHidden(true)
                Text("Search")
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("⌘K")
                    .font(.app(.subheadline, weight: .medium))
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .frame(minWidth: 180, idealWidth: 280, maxWidth: 280)
            .background(Palette.fieldFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .help("Search apps, collections and categories (⌘K)")
        .accessibilityLabel("Search")
    }
}

/// One sidebar row at the compact Macloving scale. The whole row is a button: click, keyboard and VoiceOver.
struct SidebarRow: View {
    let title: String
    let symbol: String
    /// Child rows (categories under All Apps) sit one step in: their icon lines up with the parent's label.
    var indented = false
    var badge: Int = 0
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: WindowMetrics.iconGap) {
                Image(systemName: symbol)
                    .font(.system(size: WindowMetrics.iconSize))
                    .foregroundStyle(isSelected ? Palette.selection : Palette.secondaryText)
                    .frame(width: WindowMetrics.iconColumn)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.app(.body, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                if badge > 0 {
                    Text("\(badge)")
                        .font(.app(.subheadline, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .frame(minWidth: 20, minHeight: 18)
                        .background(Palette.accentFill, in: Capsule())
                }
            }
            .padding(.leading, indented ? WindowMetrics.iconColumn + WindowMetrics.iconGap : 0)
            .padding(.horizontal, WindowMetrics.rowPadding)
            .frame(height: WindowMetrics.rowHeight)
            .contentShape(RoundedRectangle(cornerRadius: WindowMetrics.rowRadius, style: .continuous))
        }
        .buttonStyle(SidebarRowStyle(isSelected: isSelected))
        .help(title)
        .accessibilityLabel(badge > 0 ? "\(title), \(badge)" : title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Selected rows get a regular (untinted) glass surface; hovered rows a quiet fill. Same 8 pt shape for both.
private struct SidebarRowStyle: ButtonStyle {
    let isSelected: Bool
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: WindowMetrics.rowRadius, style: .continuous)
        configuration.label
            .foregroundStyle(.primary)
            .background {
                if isSelected {
                    shape.fill(Palette.sidebarSelected).shadow(color: Palette.cardShadow, radius: 1, y: 1)
                } else if isHovered || configuration.isPressed {
                    shape.fill(Palette.hoverFill)
                        .transition(.opacity)
                }
            }
            // The hover fill fades; selection moves instantly, as in Finder and Mail, so a click lands at once.
            .animation(isSelected ? nil : Motion.hover, value: isHovered)
            .onHover { isHovered = $0 }
    }
}
