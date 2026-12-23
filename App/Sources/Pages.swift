import SwiftUI

/// All Apps, or one category, with the sort order.
struct BrowsePage: View {
    enum Sort: String, CaseIterable { case name = "Name", newest = "Newest" }

    @EnvironmentObject private var store: Store
    @AppStorage("browseSort") private var sort: Sort = .name
    let categorySlug: String?

    var body: some View {
        let category = categorySlug.flatMap { store.category($0) }
        let apps = store.apps(inCategory: categorySlug).sorted(by: sort == .name ? Store.byName : Store.byNewest)
        Page {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(
                    title: category?.name ?? "All Apps",
                    subtitle: category?.description ?? "Every Macloving app. Click one to see more."
                )
                HStack(spacing: 12) {
                    Text(apps.count == 1 ? "1 app" : "\(apps.count) apps").foregroundStyle(Palette.secondaryText)
                    Spacer(minLength: 12)
                    Picker("Sort by", selection: $sort) {
                        ForEach(Sort.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .fixedSize()
                }
                Divider()
            }
            if apps.isEmpty {
                LoadingOrEmpty(symbol: "square.grid.2x2", message: "No apps here yet.")
            } else {
                AppGrid(apps: apps)
            }
        }
    }
}

/// Every collection as a folder, with what it's for underneath.
struct CollectionsPage: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        Page {
            PageHeader(title: "Collections", subtitle: "Hand-picked sets of apps that work well together. Install a whole set in one go.")
            // Collections with no apps (yet) have nothing to open, so they get no folder.
            let shown = store.collections.filter { !store.apps(inCollection: $0).isEmpty }
            if shown.isEmpty {
                LoadingOrEmpty(symbol: "rectangle.stack", message: "No collections yet.")
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 22, alignment: .top)], alignment: .leading, spacing: 26) {
                    ForEach(shown) { collection in
                        VStack(alignment: .leading, spacing: 8) {
                            FolderTile(collection: collection, tone: store.collections.firstIndex(of: collection) ?? 0, height: 150)
                            Text(collection.description)
                                .foregroundStyle(Palette.secondaryText)
                                .lineLimit(3, reservesSpace: true)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
}

/// One collection: the folder, Get the rest in one click, how many are on this Mac, and the apps in order.
struct CollectionPage: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    let slug: String

    var body: some View {
        Page {
            if let collection = store.collection(slug) {
                let apps = store.apps(inCollection: collection)
                let tone = store.collections.firstIndex(of: collection) ?? 0
                if apps.isEmpty {
                    PageHeader(title: collection.name, subtitle: collection.description)
                    EmptyState(symbol: "rectangle.stack", title: "No apps in this collection yet",
                               message: "Apps added to it on macloving.app appear here.") {
                        Button("Show All Apps") { navigator.select(.allApps) }
                    }
                } else {
                    header(collection, apps: apps, tone: tone)
                    VStack(alignment: .leading, spacing: 0) {
                        Divider()
                        ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                            if index > 0 { Divider().padding(.leading, 30 + 48 + 28) }
                            NumberedRow(number: index + 1, app: app)
                        }
                        Divider()
                    }
                    let others = store.collections.filter { $0 != collection && !store.apps(inCollection: $0).isEmpty }
                    if !others.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionHeader(title: "More Collections") { navigator.select(.collections) }
                            FolderGrid(collections: Array(others.prefix(5)))
                        }
                    }
                }
            } else {
                LoadingOrEmpty(symbol: "rectangle.stack", message: "This collection isn't available.")
            }
        }
    }

    private func header(_ collection: Catalog.Collection, apps: [CatalogApp], tone: Int) -> some View {
        let onMac = apps.filter { store.state(of: $0).installedApp != nil }.count
        let missing = store.missing(in: collection)
        let size = missing.reduce(0) { $0 + Int64($1.release?.sizeBytes ?? 0) }
        let working = missing.allSatisfy { store.jobs[$0.slug] != nil }
        return HStack(alignment: .center, spacing: 30) {
            FolderArt(apps: Array(apps.prefix(3)), tone: tone) {
                Text(collection.name).displayFont(size: 28).foregroundStyle(.white).lineLimit(2)
            }
            .frame(width: 260, height: 200)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(apps.count == 1 ? "COLLECTION · 1 APP" : "COLLECTION · \(apps.count) APPS")
                    .font(.app(.subheadline, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(Palette.folderText(tone))
                Text(collection.name).displayFont(size: 58).accessibilityAddTraits(.isHeader)
                Text(collection.description)
                    .font(.app(.title3))
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 16) {
                    if !missing.isEmpty {
                        Button(missing.count == apps.count ? "Get All \(apps.count)" : (missing.count == 1 ? "Get the Other One" : "Get the Other \(missing.count)")) {
                            store.installMissing(in: collection)
                        }
                        .buttonStyle(PillButtonStyle(kind: .solid, large: true))
                        .disabled(working)
                        .help("Install \(ListFormatter.localizedString(byJoining: missing.map(\.name)))")
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(onMac) of \(apps.count) on this Mac").font(.app(.subheadline)).foregroundStyle(Palette.secondaryText)
                        ProgressView(value: Double(onMac), total: Double(apps.count))
                            .frame(width: 180)
                            .accessibilityLabel("Apps from this collection on this Mac")
                    }
                    if size > 0 {
                        Text("About \(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) to download")
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.secondaryText)
                    }
                }
                .padding(.top, 8)
            }
            Spacer(minLength: 0)
        }
    }
}

/// A numbered row in a collection: number, icon, name, what it does, version or size, and the button.
struct NumberedRow: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    let number: Int
    let app: CatalogApp
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 14) {
            Text("\(number)")
                .font(.app(.title3).monospacedDigit())
                .foregroundStyle(Palette.secondaryText)
                .frame(width: 30, alignment: .trailing)
                .accessibilityHidden(true)
            AppIcon(app: app, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).displayFont(.title3).lineLimit(1)
                Text(app.tagline).foregroundStyle(Palette.secondaryText).lineLimit(2)
            }
            Spacer(minLength: 12)
            Text(detail).font(.app(.subheadline)).foregroundStyle(Palette.secondaryText).lineLimit(1)
            AppActionButton(app: app)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, Metrics.cellInset)
        .background(HoverBackground(isHovered: hovering))
        .padding(.horizontal, -Metrics.cellInset)
        .onHover { hovering = $0 }
        .clickableCell(label: "\(number). \(app.name), \(app.tagline)") { navigator.go(.app(app.slug)) }
        .contextMenu { AppMenuItems(app: app) }
    }

    private var detail: String {
        if let copy = store.state(of: app).installedApp { return "Installed · \(copy.version)" }
        guard let release = app.release else { return "" }
        return "\(release.version) · \(ByteCountFormatter.string(fromByteCount: Int64(release.sizeBytes), countStyle: .file))"
    }
}

/// Every result for some text: apps, then collections and categories.
struct SearchPage: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    let query: String

    var body: some View {
        let results = store.searchResults(query)
        Page {
            PageHeader(title: "Results for “\(query)”",
                       subtitle: results.isEmpty ? nil : (results.apps.count == 1 ? "1 app" : "\(results.apps.count) apps"))
            if results.isEmpty {
                EmptyState(symbol: "magnifyingglass", title: "No apps found",
                           message: "Try a different word, or browse All Apps.") {
                    Button("Show All Apps") { navigator.select(.allApps) }
                }
            } else {
                if !results.apps.isEmpty { AppGrid(apps: results.apps) }
                if !results.collections.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeader(title: "Collections")
                        FolderGrid(collections: results.collections)
                    }
                }
                if !results.categories.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Categories")
                        FlowLayout(spacing: 8) {
                            ForEach(results.categories) { category in
                                Button {
                                    navigator.select(.category(category.slug))
                                } label: {
                                    Label(category.name, systemImage: Sidebar.symbol(forCategory: category.slug))
                                }
                                .buttonStyle(ChipButtonStyle())
                            }
                        }
                    }
                }
            }
        }
    }
}

struct EmptyState<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String?
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(title).displayFont(.title3)
            if let message {
                Text(message).foregroundStyle(Palette.secondaryText).multilineTextAlignment(.center)
            }
            actions.padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
}

/// Every page while the catalog can't load and nothing was loaded before.
struct OfflinePage: View {
    @EnvironmentObject private var store: Store
    let reason: String

    var body: some View {
        VStack {
            EmptyState(symbol: "wifi.exclamationmark", title: "Can't reach Macloving",
                       message: "\(reason)\nCheck your internet connection, then try again.") {
                Button("Try Again") { Task { await store.refresh() } }
                    .disabled(store.loading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A spinner while the catalog loads, then the empty message.
struct LoadingOrEmpty: View {
    @EnvironmentObject private var store: Store
    let symbol: String
    let message: String

    var body: some View {
        if store.loading && store.apps.isEmpty {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 60)
        } else {
            EmptyState(symbol: symbol, title: message, message: nil) { EmptyView() }
        }
    }
}
