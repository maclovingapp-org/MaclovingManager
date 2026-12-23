import Foundation

/// The sidebar's items. Categories come from the website's catalog.
enum SidebarItem: Hashable {
    case discover
    case allApps
    case category(String)
    case collections
    case library
    case updates

    var route: Route {
        switch self {
        case .discover: return .discover
        case .allApps: return .allApps
        case let .category(slug): return .category(slug)
        case .collections: return .collections
        case .library: return .library
        case .updates: return .updates
        }
    }
}

/// A page in the window.
enum Route: Hashable {
    case discover
    case allApps
    case category(String)
    case collections
    case collection(String)
    case library
    case updates
    case app(String)
    /// Every result for some text, from the search popup's "Show All Results".
    case search(String)

    /// The sidebar item this page belongs to, or nil for pages opened from another page (an app, a collection).
    var sidebarItem: SidebarItem? {
        switch self {
        case .discover: return .discover
        case .allApps: return .allApps
        case let .category(slug): return .category(slug)
        case .collections: return .collections
        case .library: return .library
        case .updates: return .updates
        case .collection, .app, .search: return nil
        }
    }
}

/// Where the window is, with Back and Forward like a browser, plus the search popup and the app being removed.
@MainActor
final class Navigator: ObservableObject {
    private struct Entry: Equatable {
        let route: Route
        let sidebar: SidebarItem
    }

    @Published private var entry = Entry(route: .discover, sidebar: .discover)
    @Published private var backStack: [Entry] = []
    @Published private var forwardStack: [Entry] = []
    /// The search popup's text, and whether the popup is open (⌘F or ⌘K).
    @Published var search = ""
    @Published var isSearchPresented = false
    /// The app waiting for "Move to Trash?" confirmation.
    @Published var removing: CatalogApp?

    var route: Route { entry.route }
    /// Stays on the item a page was opened from, so an app opened from Discover keeps Discover selected.
    var sidebarSelection: SidebarItem { entry.sidebar }
    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }

    func go(_ route: Route) {
        let next = Entry(route: route, sidebar: route.sidebarItem ?? entry.sidebar)
        guard next != entry else { return }
        backStack.append(entry)
        forwardStack.removeAll()
        entry = next
    }

    func select(_ item: SidebarItem) {
        closeSearch()
        go(item.route)
    }

    /// Opens the search popup, optionally with some text already typed.
    func openSearch(_ text: String? = nil) {
        if let text { search = text }
        isSearchPresented = true
    }

    func closeSearch() {
        isSearchPresented = false
    }

    /// Opens a page from the search popup and closes it.
    func open(_ route: Route) {
        closeSearch()
        go(route)
    }

    /// The results page for some text.
    func showResults(_ text: String) {
        let query = text.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }
        open(.search(query))
    }

    func back() {
        guard let previous = backStack.popLast() else { return }
        forwardStack.append(entry)
        entry = previous
    }

    func forward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(entry)
        entry = next
    }
}
