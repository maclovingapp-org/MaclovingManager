import SwiftUI

/// Search over the window (⌘F or ⌘K): results as you type, grouped into apps, collections and categories.
/// Up and Down move, Return opens, Command-Return gets or opens the app, Esc or a click outside closes.
struct SearchPopup: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    @FocusState private var focused: Bool
    @State private var selected = 0
    /// The results scroll past this height, so the popup always fits the window.
    var maxListHeight: CGFloat = 440

    /// One row in the popup.
    enum Item: Hashable {
        case app(CatalogApp)
        case collection(Catalog.Collection)
        case category(Catalog.Category)
        case allResults(String)
    }

    var body: some View {
        let sections = self.sections
        let items = sections.flatMap(\.items)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Palette.selection)
                    .accessibilityHidden(true)
                TextField("Search apps, collections and categories", text: $navigator.search)
                    .textFieldStyle(.plain)
                    .font(.app(.title2))
                    .focused($focused)
                    .accessibilityLabel("Search")
                    .onSubmit { activate(items, command: false) }
                    .onKeyPress(.downArrow) { move(1, count: items.count); return .handled }
                    .onKeyPress(.upArrow) { move(-1, count: items.count); return .handled }
                    .onKeyPress(.return, phases: .down) { press in
                        guard press.modifiers.contains(.command) else { return .ignored }
                        activate(items, command: true)
                        return .handled
                    }
                if !navigator.search.isEmpty {
                    Button { navigator.search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .help("Clear")
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 20)
            .frame(height: 58)
            Divider()

            if items.isEmpty {
                VStack(spacing: 6) {
                    Text("No apps found").font(.app(.headline))
                    Text("Try a different word, such as pdf, clipboard or video.").foregroundStyle(Palette.secondaryText)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(sections, id: \.title) { section in
                                Text(section.title.uppercased())
                                    .font(.app(.subheadline, weight: .semibold))
                                    .tracking(0.6)
                                    .foregroundStyle(Palette.secondaryText)
                                    .padding(.horizontal, 10)
                                    .padding(.top, 10)
                                    .padding(.bottom, 4)
                                    .accessibilityAddTraits(.isHeader)
                                let start = sections.prefix { $0.title != section.title }.reduce(0) { $0 + $1.items.count }
                                ForEach(Array(section.items.enumerated()), id: \.offset) { index, item in
                                    row(item, isSelected: start + index == selected)
                                        .id(start + index)
                                        .onTapGesture { selected = start + index; activate(items, command: false) }
                                        .onHover { if $0 { selected = start + index } }
                                        .accessibilityAction { selected = start + index; activate(items, command: false) }
                                }
                            }
                        }
                        .padding(10)
                    }
                    .frame(maxHeight: maxListHeight)
                    .fixedSize(horizontal: false, vertical: true)
                    .onChange(of: selected) { _, new in proxy.scrollTo(new) }
                }
            }

            Divider()
            HStack(spacing: 16) {
                hint(["↑", "↓"], "Move")
                hint(["↩"], "Open")
                hint(["⌘", "↩"], "Get or Open app")
                hint(["esc"], "Close")
                Spacer()
            }
            .font(.app(.subheadline))
            .foregroundStyle(Palette.secondaryText)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .frame(width: 640)
        .background(Palette.popup, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.hairline))
        .shadow(color: .black.opacity(0.25), radius: 40, y: 18)
        .onAppear { focused = true; selected = 0 }
        .onChange(of: navigator.search) { _, _ in selected = 0 }
        .onExitCommand { navigator.closeSearch() }
        .accessibilityAddTraits(.isModal)
    }

    private struct Section {
        let title: String
        let items: [Item]
    }

    /// What to show: suggestions before typing, then grouped results and "Show All Results".
    private var sections: [Section] {
        let query = navigator.search.trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            return [
                Section(title: "New and Updated", items: store.newest(5).map(Item.app)),
                Section(title: "Collections", items: store.collections.prefix(3).map(Item.collection)),
            ].filter { !$0.items.isEmpty }
        }
        let results = store.searchResults(query)
        var sections: [Section] = []
        if !results.apps.isEmpty { sections.append(Section(title: "Apps", items: results.apps.prefix(6).map(Item.app))) }
        let groups = results.collections.prefix(3).map(Item.collection) + results.categories.prefix(3).map(Item.category)
        if !groups.isEmpty { sections.append(Section(title: "Collections and Categories", items: Array(groups))) }
        if !results.isEmpty { sections.append(Section(title: "More", items: [.allResults(query)])) }
        return sections
    }

    @ViewBuilder private func row(_ item: Item, isSelected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        HStack(spacing: 12) {
            switch item {
            case let .app(app):
                AppIcon(app: app, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).font(.app(.headline))
                    Text(app.tagline).font(.app(.subheadline)).foregroundStyle(isSelected ? .white : Palette.secondaryText).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(status(app)).font(.app(.subheadline)).foregroundStyle(isSelected ? .white : Palette.secondaryText)
            case let .collection(collection):
                FolderArt(apps: [], tone: store.collections.firstIndex(of: collection) ?? 0) { EmptyView() }
                    .frame(width: 40, height: 30)
                    .padding(.vertical, 5)
                VStack(alignment: .leading, spacing: 1) {
                    Text(collection.name).font(.app(.headline))
                    Text("Collection · \(store.apps(inCollection: collection).count) apps").font(.app(.subheadline))
                        .foregroundStyle(isSelected ? .white : Palette.secondaryText)
                }
                Spacer()
            case let .category(category):
                Image(systemName: Sidebar.symbol(forCategory: category.slug))
                    .font(.system(size: 18))
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(category.name).font(.app(.headline))
                    Text("Category · \(store.apps(inCategory: category.slug).count) apps").font(.app(.subheadline))
                        .foregroundStyle(isSelected ? .white : Palette.secondaryText)
                }
                Spacer()
            case let .allResults(query):
                Image(systemName: "magnifyingglass")
                    .frame(width: 40, height: 28)
                Text("Show All Results for “\(query)”").font(.app(.headline))
                Spacer()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .foregroundStyle(isSelected ? .white : .primary)
        .background(isSelected ? AnyShapeStyle(Palette.accentFill) : AnyShapeStyle(.clear), in: shape)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func status(_ app: CatalogApp) -> String {
        switch store.state(of: app) {
        case .installed: return "Installed"
        case .updateAvailable: return "Update available"
        case .comingSoon: return "Coming soon"
        case .available: return "Free"
        }
    }

    private func hint(_ keys: [String], _ label: String) -> some View {
        HStack(spacing: 4) {
            ForEach(keys, id: \.self) { key in
                Text(key)
                    .font(.app(.subheadline, weight: .medium))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Palette.panelFill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            Text(label)
        }
        .accessibilityElement(children: .combine)
    }

    private func move(_ step: Int, count: Int) {
        guard count > 0 else { return }
        selected = (selected + step + count) % count
    }

    private func activate(_ items: [Item], command: Bool) {
        guard items.indices.contains(selected) else {
            navigator.showResults(navigator.search)
            return
        }
        switch items[selected] {
        case let .app(app):
            if command {
                let action = store.action(for: app)
                store.perform(action, on: app)
                if action == .open { navigator.closeSearch() }
            } else {
                navigator.open(.app(app.slug))
            }
        case let .collection(collection): navigator.open(.collection(collection.slug))
        case let .category(category): navigator.select(.category(category.slug))
        case let .allResults(query): navigator.showResults(query)
        }
    }
}
