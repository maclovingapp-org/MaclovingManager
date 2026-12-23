import MaclovingKit
import SwiftUI

/// The window, in the Macloving main-window profile: the translucent sidebar and margins, and one opaque rounded
/// card holding the top bar (Back/Forward, refresh, search) and the page.
struct ContentView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var windowHeight: CGFloat = 760
    /// The popup's distance from the window's top, and the room its field, key hints and bottom margin take.
    private static let popupTop: CGFloat = 78
    private static let popupChrome: CGFloat = 124

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: WindowMetrics.containerRadius, style: .continuous)
        HStack(spacing: 0) {
            Sidebar()
                .frame(width: WindowMetrics.sidebarWidth)
            VStack(spacing: 0) {
                topBar
                page
                    .id(navigator.route)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Palette.container, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Palette.containerBorder, lineWidth: 1))
            .shadow(color: Palette.containerShadow, radius: 25, y: 20)
            .padding([.top, .trailing, .bottom], WindowMetrics.containerMargin)
        }
        // While the popup is open, VoiceOver stays in it.
        .accessibilityHidden(navigator.isSearchPresented)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { windowHeight = $0 }
        .overlay {
            // The scrim fades while the popup settles in from just above; both close with a quicker fade. The
            // animation lives on the ZStack, which outlives the popup, so closing animates too.
            ZStack(alignment: .top) {
                if navigator.isSearchPresented {
                    // A click outside closes the popup.
                    Color.black.opacity(0.18)
                        .contentShape(Rectangle())
                        .onTapGesture { navigator.closeSearch() }
                        .accessibilityHidden(true)
                        .transition(.opacity)
                    SearchPopup(maxListHeight: min(440, max(160, windowHeight - Self.popupTop - Self.popupChrome)))
                        .padding(.top, Self.popupTop)
                        .transition(.popup(reduceMotion: reduceMotion))
                }
            }
            .animation(navigator.isSearchPresented
                ? Motion.motion(Motion.present, reduceMotion: reduceMotion)
                : Motion.dismiss, value: navigator.isSearchPresented)
        }
        .ignoresSafeArea()
        .containerBackground(for: .window) { AuraBackground() }
        // Macloving blue for every control (switches, segments, links, progress), not the system accent.
        .tint(Palette.accent)
        // Inter for every view that doesn't set its own font (rows, buttons, labels).
        .font(.app(.body))
        .task {
            await store.refresh()
            store.startBackgroundChecks()
        }
        .confirmationDialog(
            "Move \(navigator.removing?.name ?? "this app") to the Trash?",
            isPresented: Binding(get: { navigator.removing != nil }, set: { if !$0 { navigator.removing = nil } }),
            presenting: navigator.removing
        ) { app in
            Button("Move to Trash", role: .destructive) { Task { await store.remove(app) } }
            // Return cancels: the destructive choice is never the default.
            Button("Cancel", role: .cancel) {}
                .keyboardShortcut(.defaultAction)
        } message: { _ in
            Text("The app is quit first. Your documents and settings stay on your Mac.")
        }
        .alert("Something went wrong", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: {
            Text(store.error ?? "")
        }
    }

    /// Back and Forward on the leading side; refresh, then search, on the trailing side.
    private var topBar: some View {
        TopBar {
            BarGroup {
                BarIconButton(title: "Back", symbol: "chevron.left", shortcut: "⌘[") { navigator.back() }
                    .disabled(!navigator.canGoBack)
                BarIconButton(title: "Forward", symbol: "chevron.right", shortcut: "⌘]") { navigator.forward() }
                    .disabled(!navigator.canGoForward)
            }
            Spacer(minLength: 8)
            mainAction
            BarGroup {
                BarIconButton(title: "Check for new apps and updates", symbol: "arrow.clockwise", shortcut: "⌘R") {
                    Task { await store.refresh() }
                }
                .disabled(store.loading)
            }
            BarSearchButton()
        }
    }

    /// A screen's single main action, if it has an obvious one: a solid blue capsule before the bar's buttons.
    /// Only Updates has one; an app's page keeps its button beside the icon (owner decision, 2026-11-08).
    @ViewBuilder private var mainAction: some View {
        if navigator.route == .updates, store.updates.count > 1 {
            Button("Update All") { store.updateAll() }
                .buttonStyle(PillButtonStyle(kind: .solid))
                .disabled(store.updates.allSatisfy { store.jobs[$0.slug] != nil })
                .help("Update every app that has a newer version")
        }
    }

    @ViewBuilder private var page: some View {
        if store.apps.isEmpty, let failure = store.loadFailure {
            OfflinePage(reason: failure)
        } else {
            switch navigator.route {
            case .discover: DiscoverPage()
            case .allApps: BrowsePage(categorySlug: nil)
            case let .category(slug): BrowsePage(categorySlug: slug)
            case .collections: CollectionsPage()
            case let .collection(slug): CollectionPage(slug: slug)
            case .library: LibraryPage()
            case .updates: UpdatesPage()
            case let .app(slug): AppDetailPage(slug: slug)
            case let .search(query): SearchPage(query: query)
            }
        }
    }
}

/// Discover; All Apps and its categories; Collections; then this Mac's apps and updates. Always visible, drawn
/// directly (no List), at the compact Macloving scale, with the Macloving logo at the top.
struct Sidebar: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WindowMetrics.groupGap) {
                // The Macloving logo (heart and wordmark), light or dark version, lined up with the row icons.
                Image("MaclovingLogo")
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 24)
                    .padding(.leading, WindowMetrics.rowPadding)
                    .padding(.bottom, 6)
                    .accessibilityLabel("Macloving")
                    .accessibilityAddTraits(.isHeader)

                group {
                    row("Discover", "sparkles", .discover)
                }
                group {
                    row("All Apps", "square.grid.2x2", .allApps)
                    ForEach(store.categories) { category in
                        row(category.name, Self.symbol(forCategory: category.slug), .category(category.slug), indented: true)
                    }
                    row("Collections", "rectangle.stack", .collections)
                }
                group {
                    row("My Apps", "macwindow", .library)
                    row("Updates", "arrow.down.circle", .updates, badge: store.updates.count)
                }
            }
            .padding(.horizontal, WindowMetrics.sidebarInset)
            .padding(.top, WindowMetrics.sidebarTop)
            .padding(.bottom, WindowMetrics.sidebarInset)
        }
        .scrollIndicators(.automatic)
    }

    /// The website's categories, each with its own symbol; a new category gets a folder until it has one here.
    static func symbol(forCategory slug: String) -> String {
        switch slug {
        case "productivity": return "checklist"
        case "writing-notes": return "square.and.pencil"
        case "audio": return "waveform"
        case "design-creativity": return "paintbrush"
        case "photo-video": return "photo.on.rectangle"
        case "files-documents": return "doc.on.doc"
        case "developer-tools": return "chevron.left.forwardslash.chevron.right"
        case "mac-utilities": return "wrench.and.screwdriver"
        default: return "folder"
        }
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
    }

    private func row(_ title: String, _ symbol: String, _ item: SidebarItem, indented: Bool = false, badge: Int = 0) -> some View {
        SidebarRow(title: title, symbol: symbol, indented: indented, badge: badge,
                   isSelected: navigator.sidebarSelection == item) {
            navigator.select(item)
        }
    }
}
