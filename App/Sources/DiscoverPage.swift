import SwiftUI

/// The home page: a featured story, today's collection, the latest release and this Mac's updates, then new
/// releases, collections and categories.
struct DiscoverPage: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator

    var body: some View {
        Page {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased())
                    .font(.app(.subheadline, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(Palette.secondaryText)
                Text("Discover")
                    .displayFont(size: 60)
                    .accessibilityAddTraits(.isHeader)
            }

            let stories = store.featured
            if !stories.isEmpty {
                FeaturedCarousel(apps: stories)
            }

            if !store.apps.isEmpty {
                HighlightCards()
            }

            let newest = store.newest(6)
            if !newest.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "New and Updated", subtitle: "The latest releases from Macloving.") {
                        navigator.select(.allApps)
                    }
                    AppGrid(apps: newest, maxRows: 2)
                }
            }

            let collections = store.collections.filter { !store.apps(inCollection: $0).isEmpty }
            if !collections.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Collections", subtitle: "Apps that work well together, ready to install in one go.") {
                        navigator.select(.collections)
                    }
                    FolderGrid(collections: Array(collections.prefix(8)))
                }
            }

            if !store.categories.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Browse by Category")
                    FlowLayout(spacing: 8) {
                        ForEach(store.categories) { category in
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

            if store.apps.isEmpty {
                LoadingOrEmpty(symbol: "sparkles", message: "No apps yet.")
            }
        }
    }
}

// MARK: Featured story

/// One big story at a time, with Previous and Next: the app's name, what it does, its button, and its first
/// screenshot. The whole card opens the app's page.
struct FeaturedCarousel: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    let apps: [CatalogApp]
    @State private var index = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let app = apps[min(index, apps.count - 1)]
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        GeometryReader { proxy in
            let showsPicture = proxy.size.width > 640
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(app.featured == true ? "FEATURED" : "NEW ON MACLOVING")
                        .font(.app(.subheadline, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(Palette.storyEyebrow)
                    Text(app.name)
                        .displayFont(size: 54)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                    Text(app.summary ?? app.tagline)
                        .font(.app(.title3))
                        .foregroundStyle(Palette.storySecondary)
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    HStack(spacing: 12) {
                        AppIcon(app: app, size: 48)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(app.name).font(.app(.headline)).foregroundStyle(.white)
                            Text(subtitle(app)).font(.app(.subheadline)).foregroundStyle(Palette.storySecondary)
                        }
                        AppActionButton(app: app, onStory: true)
                    }
                }
                .padding(28)
                .frame(width: showsPicture ? max(320, proxy.size.width * 0.4) : proxy.size.width, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .topLeading)
                if showsPicture, let preview = app.preview {
                    RemoteImage(url: store.resolve(preview.src), contentMode: .fill) {
                        Color.white.opacity(0.06)
                    }
                    .frame(width: proxy.size.width * 0.6 - 10, height: proxy.size.height - 34, alignment: .topLeading)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 12, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
                    .padding(.top, 34)
                    .accessibilityLabel(preview.alt)
                } else if showsPicture {
                    // No screenshot yet: the app's icon, large, so the card isn't half empty.
                    AppIcon(app: app, size: 184)
                        .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            // Each story crossfades into the next over the same card, so the card itself never moves.
            .id(app.slug)
            .transition(.opacity)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .background(LinearGradient(colors: [Palette.storyTop, Palette.storyBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(shape)
            .overlay(alignment: .bottomTrailing) { controls.padding(12) }
            .shadow(color: Palette.storyShadow, radius: 20, y: 18)
        }
        .frame(height: 300)
        .clickableCell(radius: 22, label: "Featured: \(app.name), \(app.tagline)") { navigator.go(.app(app.slug)) }
        .contextMenu { AppMenuItems(app: app) }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var controls: some View {
        if apps.count > 1 {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(apps.indices, id: \.self) { i in
                        Capsule()
                            .fill(i == index ? Color.white : Color.white.opacity(0.5))
                            .frame(width: i == index ? 18 : 6, height: 6)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Story \(index + 1) of \(apps.count)")
                storyButton("Previous story", "chevron.left") { show((index - 1 + apps.count) % apps.count) }
                storyButton("Next story", "chevron.right") { show((index + 1) % apps.count) }
            }
            .padding(.leading, 14)
            .padding([.vertical, .trailing], 4)
            // Navy behind the controls, so they stay visible over a pale screenshot.
            .background(Palette.storyTop.opacity(0.78), in: Capsule())
        }
    }

    /// One animation for the whole change (the story's crossfade and the page dots), so clicking fast through the
    /// stories retargets smoothly instead of stacking. A crossfade is already gentle, so it stays under Reduce Motion,
    /// only shorter.
    private func show(_ next: Int) {
        withAnimation(Motion.motion(Motion.swap, reduceMotion: reduceMotion)) { index = next }
    }

    private func storyButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color.white.opacity(0.16), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private func subtitle(_ app: CatalogApp) -> String {
        let category = app.categorySlug.flatMap { store.category($0)?.name }
        return ["Free", category].compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: Highlights

/// Today's collection, the latest release, and what's waiting on this Mac.
struct HighlightCards: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator

    var body: some View {
        let items = cards
        ColumnGrid(items: items, minimumWidth: 250, spacing: 16) { card, hovered in
            card.view
                .padding(.vertical, 18)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .cardBackground(accent: card.isAccent)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(hovered && !card.isAccent ? Palette.accent.opacity(0.35) : .clear)
                    .hoverAnimation(hovered))
                .padding(.horizontal, Metrics.cellInset)
                .modifier(OptionalClick(label: card.label, action: card.open))
        }
    }

    private struct Card: Identifiable {
        let id: String
        let label: String
        var isAccent = false
        var open: (() -> Void)?
        let view: AnyView
    }

    private var cards: [Card] {
        var cards: [Card] = []
        if let collection = CatalogSearch.collectionOfTheDay(store.collections.filter { !store.apps(inCollection: $0).isEmpty }) {
            cards.append(Card(id: "collection", label: "Collection: \(collection.name)",
                              open: { navigator.go(.collection(collection.slug)) },
                              view: AnyView(collectionCard(collection))))
        }
        if let latest = store.newest(1).first {
            cards.append(Card(id: "latest", label: "Just updated: \(latest.name)",
                              open: { navigator.go(.app(latest.slug)) },
                              view: AnyView(latestCard(latest))))
        }
        cards.append(thisMacCard)
        return cards
    }

    private func eyebrow(_ text: String, onAccent: Bool = false) -> some View {
        Text(text.uppercased())
            .font(.app(.subheadline, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(onAccent ? .white : Palette.eyebrow)
    }

    private func collectionCard(_ collection: Catalog.Collection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            eyebrow("Collection")
            Text(collection.name).displayFont(size: 30).lineLimit(2)
            Text(collection.description).foregroundStyle(Palette.secondaryText).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            HStack(spacing: 6) {
                ForEach(store.apps(inCollection: collection).prefix(5)) { AppIcon(app: $0, size: 36) }
            }
        }
    }

    private func latestCard(_ app: CatalogApp) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            eyebrow("Just Updated")
            HStack(spacing: 12) {
                AppIcon(app: app, size: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(app.name) \(app.release?.version ?? "")").displayFont(size: 26).lineLimit(1)
                    if let date = app.release?.date {
                        Text(date.formatted(date: .abbreviated, time: .omitted)).font(.app(.subheadline)).foregroundStyle(Palette.secondaryText)
                    }
                }
            }
            Text(app.releaseNote ?? app.tagline)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var thisMacCard: Card {
        let updates = store.updates
        if !updates.isEmpty {
            let names = ListFormatter.localizedString(byJoining: updates.prefix(3).map(\.name))
            return Card(id: "mac", label: "\(updates.count) updates ready", isAccent: true, view: AnyView(
                VStack(alignment: .leading, spacing: 8) {
                    eyebrow("On This Mac", onAccent: true)
                    Text(updates.count == 1 ? "1 update ready" : "\(updates.count) updates ready")
                        .displayFont(size: 32).foregroundStyle(.white)
                    Text(updates.count > 3 ? "\(names) and more have newer versions." : "\(names) \(updates.count == 1 ? "has a newer version" : "have newer versions").")
                        .foregroundStyle(.white).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    HStack(spacing: 8) {
                        Button(updates.count == 1 ? "Update" : "Update All") { store.updateAll() }
                            .buttonStyle(OnAccentButtonStyle(filled: true))
                            .disabled(updates.allSatisfy { store.jobs[$0.slug] != nil })
                        Button("Review") { navigator.select(.updates) }
                            .buttonStyle(OnAccentButtonStyle(filled: false))
                    }
                }))
        }
        let installed = store.installedApps
        if !installed.isEmpty {
            return Card(id: "mac", label: "My Apps: everything is up to date", open: { navigator.select(.library) }, view: AnyView(
                VStack(alignment: .leading, spacing: 8) {
                    eyebrow("On This Mac")
                    Text("Everything is up to date").displayFont(size: 30).lineLimit(2)
                    Text(installed.count == 1 ? "1 Macloving app on this Mac." : "\(installed.count) Macloving apps on this Mac.")
                        .foregroundStyle(Palette.secondaryText)
                    Spacer(minLength: 6)
                    HStack(spacing: -6) {
                        ForEach(installed.prefix(6)) { AppIcon(app: $0, size: 34) }
                    }
                }))
        }
        let starter = store.collection("start-here") ?? store.collections.first
        return Card(id: "mac", label: "Get started", view: AnyView(
            VStack(alignment: .leading, spacing: 8) {
                eyebrow("Get Started")
                Text("Set up your Mac").displayFont(size: 30)
                Text(starter.map { $0.description } ?? "Pick an app and click Get to install it.")
                    .foregroundStyle(Palette.secondaryText).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                if let starter, !store.missing(in: starter).isEmpty {
                    Button("Get \(starter.name)") { store.installMissing(in: starter) }
                        .buttonStyle(PillButtonStyle(kind: .solid, large: true))
                }
            }))
    }
}

/// Makes a card clickable only when it has somewhere to go (the updates card has its own buttons).
private struct OptionalClick: ViewModifier {
    let label: String
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content.clickableCell(radius: 18, label: label, action: action)
        } else {
            content.accessibilityElement(children: .contain).accessibilityLabel(label)
        }
    }
}

// MARK: Folders

/// Collections as folders, like macloving.app: a tab, a tinted body, the first apps peeking out, the name and count.
struct FolderGrid: View {
    @EnvironmentObject private var store: Store
    let collections: [Catalog.Collection]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 260), spacing: 16)], alignment: .leading, spacing: 16) {
            ForEach(collections) { collection in
                FolderTile(collection: collection, tone: store.collections.firstIndex(of: collection) ?? 0)
            }
        }
    }
}

struct FolderTile: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    let collection: Catalog.Collection
    let tone: Int
    var height: CGFloat = 132
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let apps = store.apps(inCollection: collection)
        // The icons rise out of the folder on hover; under Reduce Motion they stay put (the cell's hover fill
        // still answers the pointer).
        FolderArt(apps: Array(apps.prefix(3)), tone: tone, lift: hovering && !reduceMotion ? 4 : 0) {
            HStack(alignment: .bottom) {
                Text(collection.name)
                    .displayFont(size: 24)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                Text("\(apps.count)")
                    .font(.app(.subheadline, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.22), in: Capsule())
                    .accessibilityHidden(true)
            }
        }
        .frame(height: height)
        .onHover { hovering = $0 }
        .hoverAnimation(hovering)
        .clickableCell(radius: 18, label: "\(collection.name), \(apps.count) apps") { navigator.go(.collection(collection.slug)) }
        .help(collection.description)
    }
}

/// The folder drawing: a tab, the back, icons peeking out, and a tinted front with the label on it.
struct FolderArt<Label: View>: View {
    let apps: [CatalogApp]
    let tone: Int
    var lift: CGFloat = 0
    @ViewBuilder var label: Label

    var body: some View {
        let colors = Palette.folderTone(tone)
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let icon = min(h * 0.36, w * 0.24)
            ZStack(alignment: .topLeading) {
                UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12, style: .continuous)
                    .fill(colors.bottom)
                    .frame(width: w * 0.42, height: h * 0.2)
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(colors.bottom)
                    .frame(height: h * 0.9)
                    .offset(y: h * 0.1)
                HStack(spacing: icon * 0.12) {
                    ForEach(Array(apps.enumerated()), id: \.offset) { index, app in
                        AppIcon(app: app, size: icon)
                            .rotationEffect(.degrees(Double(index - 1) * 5))
                    }
                }
                .padding(.leading, w * 0.07)
                .offset(y: h * 0.14 - lift)
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [colors.top.opacity(0.92), colors.bottom], startPoint: .top, endPoint: .bottom))
                    .overlay(alignment: .top) {
                        RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 1)
                            .mask(Rectangle().frame(height: 2).frame(maxHeight: .infinity, alignment: .top))
                    }
                    .frame(height: h * 0.56)
                    .overlay(alignment: .bottomLeading) { label.padding(14) }
                    .offset(y: h * 0.44)
            }
            .shadow(color: colors.bottom.opacity(0.3), radius: 10, y: 6)
        }
    }
}

// MARK: Layout

/// Lays children out left to right, wrapping to new lines: category chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            line = max(line, size.height)
        }
        return CGSize(width: min(widest, width), height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += line + spacing; line = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

/// Buttons on the accent-coloured card: a white capsule with deep blue text, or a darker blue one.
struct OnAccentButtonStyle: ButtonStyle {
    let filled: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(.body, weight: .semibold))
            .padding(.horizontal, 16)
            .frame(height: 32)
            .foregroundStyle(filled ? Palette.onWhiteBlue : .white)
            .background(filled ? Color.white : Color.black.opacity(0.22), in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.5)
            .pressAnimation(configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// A category chip, as in the concepts: white with a hairline border (dark: a faint fill).
struct ChipButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(.body))
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(Palette.card, in: Capsule())
            .overlay(Capsule().strokeBorder(hovering ? Palette.accent.opacity(0.5) : Palette.hairline))
            .overlay(Capsule().fill(Color.black.opacity(configuration.isPressed ? 0.08 : 0)))
            .hoverAnimation(hovering)
            .pressAnimation(configuration.isPressed)
            .contentShape(Capsule())
            .onHover { hovering = $0 }
    }
}
