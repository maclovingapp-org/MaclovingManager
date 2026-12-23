import SwiftUI

/// The Go menu: Back, Forward and every main page, plus View › Check for New Apps and Updates. The top bar's
/// buttons do the same, but the menu bar is where people look for a shortcut.
struct NavigationCommands: Commands {
    @ObservedObject var store: Store
    @ObservedObject var navigator: Navigator
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button("Check for New Apps and Updates") { Task { await store.refresh() } }
                .keyboardShortcut("r")
                .disabled(store.loading)
        }
        CommandMenu("Go") {
            Button("Back") { navigator.back() }
                .keyboardShortcut("[")
                .disabled(!navigator.canGoBack)
            Button("Forward") { navigator.forward() }
                .keyboardShortcut("]")
                .disabled(!navigator.canGoForward)
            Divider()
            page("Discover", "1", .discover)
            page("All Apps", "2", .allApps)
            page("Collections", "3", .collections)
            page("My Apps", "4", .library)
            page("Updates", "5", .updates)
        }
    }

    private func page(_ title: String, _ key: KeyEquivalent, _ item: SidebarItem) -> some View {
        Button(title) {
            // With the menu bar item on, the window may be closed.
            openWindow(id: "main")
            navigator.select(item)
        }
        .keyboardShortcut(key)
    }
}
