import AppKit
import SwiftUI

/// One app, like a product page in the App Store: its icon and button, the facts, screenshots, what's new,
/// the description and features, privacy and permissions, questions, and apps like it.
struct AppDetailPage: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    let slug: String
    @State private var enlarged: Int?
    @State private var showsHistory = false

    var body: some View {
        Page {
            if let app = store.app(slug) {
                let details = store.details[slug]
                header(app)
                FactStrip(facts: facts(app, details))
                screenshots(app, details)
                whatsNewAndAbout(app, details)
                if let details, !details.features.isEmpty {
                    features(details.features)
                }
                if let details, details.privacy != nil || !details.permissions.isEmpty {
                    privacy(app, details)
                }
                if let copy = store.state(of: app).installedApp {
                    onThisMac(app, copy: copy)
                }
                if let details, !details.faqs.isEmpty {
                    faqs(details.faqs)
                }
                let collections = store.collections(containing: app)
                if !collections.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeader(title: "In Collections")
                        FolderGrid(collections: collections)
                    }
                }
                let related = store.related(to: app)
                if !related.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeader(title: "You Might Also Like")
                        AppGrid(apps: related, maxRows: 1)
                    }
                }
            } else {
                LoadingOrEmpty(symbol: "questionmark.app", message: "This app isn't available.")
            }
        }
        .task(id: slug) {
            if let app = store.app(slug) { await store.loadDetails(app) }
        }
        .sheet(isPresented: Binding(get: { enlarged != nil }, set: { if !$0 { enlarged = nil } })) {
            if let app = store.app(slug) {
                ScreenshotViewer(shots: shots(app, store.details[slug]), index: enlarged ?? 0)
                    .environmentObject(store)
            }
        }
        .sheet(isPresented: $showsHistory) {
            if let app = store.app(slug) {
                VersionHistory(app: app, versions: store.details[slug]?.history ?? [])
            }
        }
    }

    // MARK: Header

    private func header(_ app: CatalogApp) -> some View {
        HStack(alignment: .center, spacing: 24) {
            AppIcon(app: app, size: 128)
            VStack(alignment: .leading, spacing: 6) {
                Text(app.name)
                    .displayFont(size: 56)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                Text(app.tagline)
                    .font(.app(.title3))
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    AppActionButton(app: app, size: .large)
                    if store.action(for: app) == .update {
                        Button("Open") { store.launch(app) }.buttonStyle(PillButtonStyle(kind: .neutral, large: true))
                    }
                    Menu {
                        AppMenuItems(app: app, showsDetails: false)
                        if let url = URL(string: app.pageUrl) {
                            Divider()
                            ShareLink("Share…", item: url)
                            Button("Copy Link") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(url.absoluteString, forType: .string)
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .menuStyle(.button)
                    .menuIndicator(.hidden)
                    .controlSize(.large)
                    .fixedSize()
                    .help("More")
                    .accessibilityLabel("More for \(app.name)")
                }
                .padding(.top, 10)
                Text(priceNote(app))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryText)
            }
            Spacer(minLength: 0)
        }
    }

    private func facts(_ app: CatalogApp, _ details: AppDetails?) -> [Fact] {
        var facts: [Fact] = []
        if let release = app.release {
            facts.append(Fact(label: "Version", value: release.version))
            facts.append(Fact(label: "Size", value: ByteCountFormatter.string(fromByteCount: Int64(release.sizeBytes), countStyle: .file)))
            facts.append(Fact(label: "Requires", value: "macOS \(Self.shortVersion(release.minMacOS))"))
        }
        if let category = app.categorySlug.flatMap({ store.category($0) }) {
            facts.append(Fact(label: "Category", value: category.name))
        }
        facts.append(Fact(label: "Price", value: "Free"))
        if let developer = details?.developer, !developer.isEmpty {
            facts.append(Fact(label: "Developer", value: developer))
        } else if let date = app.release?.date {
            facts.append(Fact(label: "Updated", value: date.formatted(date: .abbreviated, time: .omitted)))
        }
        return facts
    }

    // MARK: Screenshots

    private func shots(_ app: CatalogApp, _ details: AppDetails?) -> [Screenshot] {
        if let details, !details.screenshots.isEmpty { return details.screenshots }
        return app.preview.map { [$0] } ?? []
    }

    @ViewBuilder private func screenshots(_ app: CatalogApp, _ details: AppDetails?) -> some View {
        let shots = shots(app, details)
        if !shots.isEmpty {
            ScreenshotStrip(shots: shots) { enlarged = $0 }
        }
    }

    // MARK: What's new and description

    private func whatsNewAndAbout(_ app: CatalogApp, _ details: AppDetails?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 36) {
                whatsNew(app, details).frame(width: 340, alignment: .topLeading)
                about(app, details).frame(maxWidth: .infinity, alignment: .topLeading)
            }
            VStack(alignment: .leading, spacing: 28) {
                whatsNew(app, details)
                about(app, details)
            }
        }
    }

    private func whatsNew(_ app: CatalogApp, _ details: AppDetails?) -> some View {
        let latest = details?.history.first
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("What's New").displayFont(.title2).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if (details?.history.count ?? 0) > 1 {
                    Button("Version History") { showsHistory = true }.buttonStyle(TextLinkStyle())
                }
            }
            if let version = latest?.version ?? app.release?.version {
                let date = latest?.date ?? app.release?.date
                Text(["Version \(version)", date?.formatted(date: .abbreviated, time: .omitted)].compactMap { $0 }.joined(separator: " · "))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryText)
            }
            if let lines = latest?.lines(for: app.name), !lines.isEmpty {
                NoteList(lines: lines, limit: 4)
            } else if let summary = app.releaseNote {
                Text(summary).fixedSize(horizontal: false, vertical: true)
            } else if details == nil {
                ProgressView().controlSize(.small)
            } else {
                Text("No notes for this version.").foregroundStyle(Palette.secondaryText)
            }
        }
    }

    private func about(_ app: CatalogApp, _ details: AppDetails?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("About \(app.name)").displayFont(.title2).accessibilityAddTraits(.isHeader)
            let paragraphs = details.map { $0.description.isEmpty ? [$0.summary ?? app.tagline] : $0.description }
                ?? [app.summary ?? app.tagline]
            ExpandableText(paragraphs: paragraphs, collapsedParagraphs: 2)
        }
    }

    // MARK: Features

    private func features(_ features: [AppDetails.Feature]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Features")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 24, alignment: .top)], alignment: .leading, spacing: 18) {
                ForEach(features, id: \.title) { feature in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(feature.title).font(.app(.headline))
                        Text(feature.body).foregroundStyle(Palette.secondaryText).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: Privacy, permissions and requirements

    private func privacy(_ app: CatalogApp, _ details: AppDetails) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Privacy and Permissions")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
                if let privacy = details.privacy {
                    InfoPanel(symbol: "hand.raised", title: "Your Data") {
                        Text(privacy.data)
                        Text(privacy.network).foregroundStyle(Palette.secondaryText)
                        if let ai = privacy.ai, !ai.isEmpty { Text(ai).foregroundStyle(Palette.secondaryText) }
                    }
                }
                if !details.permissions.isEmpty {
                    InfoPanel(symbol: "lock.shield", title: "Asks For") {
                        ForEach(details.permissions, id: \.name) { permission in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(permission.name).font(.app(.headline))
                                Text(permission.reason).foregroundStyle(Palette.secondaryText)
                            }
                        }
                    }
                }
                if let requirements = details.requirements {
                    InfoPanel(symbol: "desktopcomputer", title: "Requirements") {
                        Text("macOS \(Self.shortVersion(requirements.minMacOS)) or later")
                        Text(Self.architectures(requirements.architectures)).foregroundStyle(Palette.secondaryText)
                        if let disk = requirements.diskSpace, !disk.isEmpty { Text(disk).foregroundStyle(Palette.secondaryText) }
                        ForEach(requirements.notes ?? [], id: \.self) { Text($0).foregroundStyle(Palette.secondaryText) }
                    }
                }
            }
        }
    }

    // MARK: On this Mac

    private func onThisMac(_ app: CatalogApp, copy: InstalledApp) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "On This Mac")
            Panel {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Palette.success)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Version \(copy.version) is installed").font(.app(.headline))
                        Text(copy.url.deletingLastPathComponent().path)
                            .foregroundStyle(Palette.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 12)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([copy.url]) }
                    if !store.isThisApp(app) {
                        Button("Move to Trash…") { navigator.removing = app }
                    }
                }
            }
        }
    }

    // MARK: Questions

    private func faqs(_ faqs: [AppDetails.FAQ]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Questions")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(faqs.enumerated()), id: \.offset) { index, faq in
                    if index > 0 { Divider() }
                    DisclosureGroup {
                        Text(faq.a)
                            .foregroundStyle(Palette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.bottom, 10)
                    } label: {
                        Text(faq.q).font(.app(.headline)).padding(.vertical, 10)
                    }
                }
            }
        }
    }

    private func priceNote(_ app: CatalogApp) -> String {
        if case .comingSoon = store.state(of: app) { return "Not released yet." }
        return "Free. No account needed."
    }

    /// "14.0" → "14", "13.5" stays "13.5".
    static func shortVersion(_ version: String) -> String {
        version.hasSuffix(".0") ? String(version.dropLast(2)) : version
    }

    static func architectures(_ values: [String]) -> String {
        let names = values.map { $0 == "apple_silicon" ? "Apple silicon" : $0 == "intel" ? "Intel" : $0 }
        return names.isEmpty ? "" : "For " + ListFormatter.localizedString(byJoining: names)
    }
}

// MARK: Parts

struct Fact: Hashable {
    let label: String
    let value: String
}

/// Label-over-value facts in one row with dividers, or a wrapping grid when the row doesn't fit.
struct FactStrip: View {
    let facts: [Fact]

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
                        if index > 0 { Divider().frame(height: 34).padding(.horizontal, 18) }
                        item(fact).fixedSize()
                    }
                    Spacer(minLength: 0)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading, spacing: 12) {
                    ForEach(facts, id: \.self) { item($0) }
                }
            }
            .padding(.vertical, 12)
            Divider()
        }
    }

    private func item(_ fact: Fact) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(fact.label.uppercased())
                .font(.app(.subheadline, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(Palette.secondaryText)
            Text(fact.value).font(.app(.headline)).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Screenshots side by side at one height; scrolls sideways when they don't fit, with Previous and Next.
struct ScreenshotStrip: View {
    @EnvironmentObject private var store: Store
    let shots: [Screenshot]
    let open: (Int) -> Void
    @State private var position: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let height: CGFloat = 290
        ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(Array(shots.enumerated()), id: \.offset) { index, shot in
                    Button { open(index) } label: {
                        RemoteImage(url: store.resolve(shot.src), contentMode: .fill) {
                            Palette.panelFill
                        }
                        .frame(width: height * shot.aspectRatio, height: height)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.hairline))
                    }
                    .buttonStyle(.plain)
                    .help("Enlarge")
                    .accessibilityLabel("Screenshot \(index + 1) of \(shots.count): \(shot.alt)")
                    .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $position)
        .scrollIndicators(.never)
        .overlay(alignment: .trailing) {
            if shots.count > 1 {
                let current = position ?? 0
                // One container, so the two glass buttons share a single sampling pass and blend as one piece of
                // glass instead of two separate lenses over the screenshot.
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        pager("Previous screenshot", "chevron.left", enabled: current > 0) { scroll(to: current - 1) }
                        pager("Next screenshot", "chevron.right", enabled: current < shots.count - 1) { scroll(to: current + 1) }
                    }
                }
                .padding(10)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }

    /// Scrolls with an explicit animation at the click, not an implicit one on `position`: the user's own scrolling
    /// also writes `position`, and an implicit animation would fight the scroll view's momentum. Under Reduce
    /// Motion the strip jumps straight to the screenshot.
    private func scroll(to target: Int) {
        Motion.withMotion(Motion.move, reduceMotion: reduceMotion) {
            position = min(max(0, target), shots.count - 1)
        }
    }

    private func pager(_ title: String, _ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                // At either end only the symbol dims: glass itself is never faded.
                .foregroundStyle(enabled ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                .frame(width: 32, height: 32)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        // The system's interactive glass gives the press response; nothing here fakes it.
        .glassEffect(.regular.interactive(), in: .circle)
        .disabled(!enabled)
        .help(title)
        .accessibilityLabel(title)
    }
}

/// A screenshot as large as the window allows, with the arrow keys to move through them.
struct ScreenshotViewer: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let shots: [Screenshot]
    @State var index: Int

    var body: some View {
        let shot = shots[min(index, shots.count - 1)]
        VStack(spacing: 12) {
            RemoteImage(url: store.resolve(shot.src)) { ProgressView() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel(shot.alt)
            HStack {
                Text(shot.caption ?? shot.alt).foregroundStyle(Palette.secondaryText).lineLimit(2)
                Spacer()
                if shots.count > 1 {
                    Button { index = (index - 1 + shots.count) % shots.count } label: { Image(systemName: "chevron.left") }
                        .keyboardShortcut(.leftArrow, modifiers: [])
                        .help("Previous screenshot")
                        .accessibilityLabel("Previous screenshot")
                    Text("\(index + 1) of \(shots.count)").monospacedDigit().foregroundStyle(Palette.secondaryText)
                    Button { index = (index + 1) % shots.count } label: { Image(systemName: "chevron.right") }
                        .keyboardShortcut(.rightArrow, modifiers: [])
                        .help("Next screenshot")
                        .accessibilityLabel("Next screenshot")
                }
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(minWidth: 820, idealWidth: 1100, minHeight: 560, idealHeight: 760)
    }
}

/// Every published version with its notes.
struct VersionHistory: View {
    @Environment(\.dismiss) private var dismiss
    let app: CatalogApp
    let versions: [AppDetails.Version]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(app.name) Version History").displayFont(.title2).padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(versions) { version in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(version.version).font(.app(.headline))
                                Spacer()
                                Text(version.date.formatted(date: .abbreviated, time: .omitted)).foregroundStyle(Palette.secondaryText)
                            }
                            NoteList(lines: version.lines(for: app.name))
                        }
                    }
                }
                .padding(20)
            }
            Divider()
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 560, height: 560)
    }
}

/// Release notes as a bulleted list, with More when there are more than `limit` lines.
struct NoteList: View {
    let lines: [String]
    var limit: Int?
    @State private var expanded = false

    var body: some View {
        let shown = expanded || limit == nil ? lines : Array(lines.prefix(limit!))
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").foregroundStyle(Palette.secondaryText).accessibilityHidden(true)
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let limit, lines.count > limit {
                Button(expanded ? "Less" : "More") { expanded.toggle() }.buttonStyle(TextLinkStyle())
            }
        }
    }
}

/// Paragraphs that show the first few and expand with More.
struct ExpandableText: View {
    let paragraphs: [String]
    var collapsedParagraphs = 2
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array((expanded ? paragraphs : Array(paragraphs.prefix(collapsedParagraphs))).enumerated()), id: \.offset) { _, text in
                Text(text).fixedSize(horizontal: false, vertical: true)
            }
            if paragraphs.count > collapsedParagraphs {
                Button(expanded ? "Less" : "More") { expanded.toggle() }.buttonStyle(TextLinkStyle())
            }
        }
    }
}

/// A flat panel with a symbol and a title, for privacy, permissions and requirements.
struct InfoPanel<Content: View>: View {
    let symbol: String
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .font(.app(.headline))
                .foregroundStyle(.primary)
            content
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardBackground(radius: 16)
    }
}
