import AppKit
import SwiftUI

/// An app's icon from the website, with a quiet placeholder while it loads.
struct AppIcon: View {
    @EnvironmentObject private var store: Store
    let app: CatalogApp
    let size: CGFloat

    var body: some View {
        RemoteImage(url: store.iconURL(app)) {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(Palette.hoverFill)
                .padding(size * 0.09)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The page title, an optional line under it, and controls on the right (filters, Update All).
struct PageHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .displayFont(.title)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.app(.body))
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            trailing
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// A section title inside a page, with an optional "See All" on the right.
struct SectionHeader: View {
    let title: String
    var subtitle: String?
    var seeAll: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).displayFont(.title3).accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle).foregroundStyle(Palette.secondaryText).lineLimit(2)
                }
            }
            Spacer(minLength: 12)
            if let seeAll {
                Button("See All", action: seeAll)
                    .buttonStyle(TextLinkStyle())
            }
        }
    }
}

/// The scrolling page every section uses: same margins and widths everywhere.
struct Page<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                content
            }
            .padding(.horizontal, Metrics.pageInset)
            .padding(.top, 26)
            .padding(.bottom, 32)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The main button for an app, in two sizes: small capsules in lists, large on the app's page.
struct AppActionButton: View {
    enum Size { case compact, large }

    @EnvironmentObject private var store: Store
    let app: CatalogApp
    var size: Size = .compact
    /// On the featured story's dark card.
    var onStory = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let action = store.action(for: app)
        // Get, progress and Open take turns in one spot: each state settles in as the last one fades. The animation
        // sits outside the switch so the outgoing state animates too.
        ZStack {
            switch action {
            case .working:
                if let job = store.jobs[app.slug] {
                    JobProgress(app: app, job: job, large: size == .large)
                        .transition(.stateSwap(reduceMotion: reduceMotion))
                }
            case .comingSoon:
                Text("Coming Soon")
                    .font(.app(size == .large ? .body : .subheadline))
                    .foregroundStyle(Palette.secondaryText)
            default:
                Button(title(action)) { store.perform(action, on: app) }
                    .help(help(action))
                    .buttonStyle(PillButtonStyle(kind: kind(action), large: size == .large))
                    .transition(.stateSwap(reduceMotion: reduceMotion))
            }
        }
        .animation(Motion.motion(Motion.swap, reduceMotion: reduceMotion), value: stateKey(action))
    }

    /// Which state the button is in, ignoring the job's changing label, so progress updates don't re-run the swap.
    private func stateKey(_ action: Store.Action) -> String {
        if case .working = action { return "working" }
        return action == .comingSoon ? "comingSoon" : title(action)
    }

    /// As in the concepts: on a story, a white pill; on an app's page, solid blue (Open stays neutral);
    /// in lists, pale blue for Get and Update and grey for Open.
    private func kind(_ action: Store.Action) -> PillButtonStyle.Kind {
        if onStory { return .white }
        if action == .open { return .neutral }
        return size == .large ? .solid : .soft
    }

    private func title(_ action: Store.Action) -> String {
        switch action {
        case .install: return size == .large ? "Install" : "Get"
        case .open: return "Open"
        case .update: return "Update"
        case .working, .comingSoon: return ""
        }
    }

    private func help(_ action: Store.Action) -> String {
        switch action {
        case .install: return "Download \(app.name) and install it in Applications"
        case .open: return "Open \(app.name)"
        case .update: return "Update \(app.name) to \(app.release?.version ?? "the newest version")"
        case .working, .comingSoon: return ""
        }
    }
}

/// A clickable tile in the app grids: icon, what it does, its name, price and button.
struct AppTile: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    let app: CatalogApp
    var isHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            AppIcon(app: app, size: 64)
            VStack(alignment: .leading, spacing: 3) {
                // The name in the title serif, then what it does in Inter: two lines reserved so the price
                // rows of neighbouring tiles line up, a third only when needed.
                Text(app.name)
                    .displayFont(.title3)
                    .lineLimit(1)
                Text(app.tagline)
                    .font(.app(.body))
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(2...3)
                    .fixedSize(horizontal: false, vertical: true)
                // Pinned to the bottom, so every tile in a row has its price and button on one line.
                Spacer(minLength: 6)
                HStack(spacing: 10) {
                    Text("Free").font(.app(.subheadline)).foregroundStyle(Palette.secondaryText)
                    Spacer(minLength: 0)
                    AppActionButton(app: app)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(Metrics.cellInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(HoverBackground(isHovered: isHovered))
        .clickableCell(label: "\(app.name), \(app.tagline)") { navigator.go(.app(app.slug)) }
        .contextMenu { AppMenuItems(app: app) }
    }
}

/// Shared geometry for the hover backgrounds that cells draw outside their content column.
enum Metrics {
    /// How far a cell's hover background reaches past its content; grids pull back by this much so content
    /// lines up with the page's text edge.
    static let cellInset: CGFloat = 10
    static let hoverRadius: CGFloat = 12
    /// The page's content edge inside the card: past the top bar's 14 pt so text doesn't crowd the card corners.
    static let pageInset: CGFloat = 34
}

/// Makes a whole cell (tile, row, card) open something: by click, by keyboard (Tab to it, then Return or Space,
/// with a focus ring in the cell's shape), and by VoiceOver. Buttons inside the cell keep working on their own,
/// and stay separate accessibility elements.
struct ClickableCell: ViewModifier {
    let radius: CGFloat
    let label: String
    let action: () -> Void

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .contentShape(.interaction, shape)
            .contentShape(.focusEffect, shape)
            .onTapGesture(perform: action)
            .focusable(interactions: .activate)
            .onKeyPress(keys: [.return, .space]) { _ in
                action()
                return .handled
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
            .accessibilityAction(named: "Show Details", action)
    }
}

extension View {
    func clickableCell(radius: CGFloat = Metrics.hoverRadius, label: String, action: @escaping () -> Void) -> some View {
        modifier(ClickableCell(radius: radius, label: label, action: action))
    }
}

/// The rounded hover background every clickable cell uses.
struct HoverBackground: View {
    let isHovered: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: Metrics.hoverRadius, style: .continuous)
            .fill(isHovered ? Palette.hoverFill : .clear)
            .hoverAnimation(isHovered)
    }
}

/// Lays items out in equal columns that fit the width, row by row. Every cell in a row gets the row's height,
/// short last rows keep the same column widths, and optional separators sit only between rows, hidden next to a
/// hovered cell so they never cut into its rounded background.
struct ColumnGrid<Item: Identifiable, Cell: View>: View where Item.ID: Hashable {
    let items: [Item]
    var minimumWidth: CGFloat = 250
    var spacing: CGFloat = 20
    var rowSpacing: CGFloat = 16
    var maxRows: Int?
    var separators = false
    /// Where separators start, measured from the cell's content edge (past the icon).
    var separatorInset: CGFloat = 0
    @ViewBuilder let cell: (Item, Bool) -> Cell

    @State private var width: CGFloat = 0
    @State private var hovered: Item.ID?

    var body: some View {
        let columns = columnCount
        let rows = rows(columns)
        Grid(alignment: .topLeading, horizontalSpacing: spacing, verticalSpacing: separators ? 0 : rowSpacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                GridRow {
                    ForEach(0..<columns, id: \.self) { column in
                        if column < row.count {
                            let item = row[column]
                            cell(item, hovered == item.id)
                                .onHover { inside in
                                    if inside { hovered = item.id } else if hovered == item.id { hovered = nil }
                                }
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                        }
                    }
                }
                if separators, index < rows.count - 1 {
                    GridRow {
                        ForEach(0..<columns, id: \.self) { column in
                            let above = column < row.count ? row[column].id : nil
                            let below = column < rows[index + 1].count ? rows[index + 1][column].id : nil
                            Divider()
                                .padding(.leading, Metrics.cellInset + separatorInset)
                                .padding(.trailing, Metrics.cellInset)
                                .opacity(above == nil || below == nil || hovered == above || hovered == below ? 0 : 1)
                                .hoverAnimation(hovered)
                        }
                    }
                }
            }
        }
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { width = proxy.size.width }
                .onChange(of: proxy.size.width) { _, new in width = new }
        })
        .padding(.horizontal, -Metrics.cellInset)
    }

    private var columnCount: Int {
        let usable = width
        return max(1, Int((usable + spacing) / (minimumWidth + spacing)))
    }

    private func rows(_ columns: Int) -> [[Item]] {
        var shown = items
        if let maxRows { shown = Array(shown.prefix(columns * maxRows)) }
        return stride(from: 0, to: shown.count, by: columns).map { Array(shown[$0..<min($0 + columns, shown.count)]) }
    }
}

/// The app grid: three columns in a normal window, two when it's narrow. With `maxRows`, only as many apps as fit
/// in that many rows (Discover's collection rows).
struct AppGrid: View {
    let apps: [CatalogApp]
    var maxRows: Int?

    var body: some View {
        ColumnGrid(items: apps, maxRows: maxRows) { app, hovered in
            AppTile(app: app, isHovered: hovered)
        }
    }
}

/// The items in an app's ⋯ menu and context menu.
struct AppMenuItems: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    let app: CatalogApp
    var showsDetails = true

    var body: some View {
        if showsDetails {
            Button("Show Details") { navigator.go(.app(app.slug)) }
        }
        if store.jobs[app.slug] != nil {
            Button("Cancel") { store.cancel(app) }
        }
        Button("Show on macloving.app") { store.openPage(app) }
        if let copy = store.state(of: app).installedApp {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([copy.url]) }
            if !store.isThisApp(app) {
                Divider()
                Button("Move to Trash…") { navigator.removing = app }
            }
        }
    }
}

/// A quiet rounded panel inside the card (options, On This Mac).
struct Panel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Palette.panelFill)
            )
    }
}

/// The concepts' pill buttons: solid Macloving blue, pale blue with deep blue text, neutral grey, or white
/// (on blue and on the featured story).
struct PillButtonStyle: ButtonStyle {
    enum Kind { case solid, soft, neutral, white }

    var kind: Kind
    var large = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let (fill, text): (Color, Color) = switch kind {
        case .solid: (Palette.accentFill, .white)
        case .soft: (Palette.accentSoft, Palette.accentSoftText)
        case .neutral: (Palette.neutralFill, Palette.neutralText)
        case .white: (.white, Palette.onWhiteBlue)
        }
        configuration.label
            .font(.app(large ? .title3 : .subheadline, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, large ? 22 : 14)
            .frame(minWidth: large ? 96 : 64, minHeight: large ? 34 : 26)
            .foregroundStyle(text)
            .background(fill, in: Capsule())
            .overlay(Capsule().fill(Color.black.opacity(configuration.isPressed ? 0.12 : (hovering && isEnabled ? 0.05 : 0))))
            .opacity(isEnabled ? 1 : 0.5)
            .hoverAnimation(hovering)
            .pressAnimation(configuration.isPressed)
            .contentShape(Capsule())
            .onHover { hovering = $0 }
    }
}

/// A text link ("See All", "More", "Version History"): blue that reads at 13 pt, underlined under the pointer.
struct TextLinkStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(.body, weight: .medium))
            .foregroundStyle(Palette.link)
            .underline(hovering)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

/// An app in the install queue: a ring that fills while it downloads (click to stop), then a spinner while it
/// installs. Waiting apps show a ring with Cancel too.
struct JobProgress: View {
    @EnvironmentObject private var store: Store
    let app: CatalogApp
    let job: Store.Job
    var large = false

    var body: some View {
        let ring: CGFloat = large ? 26 : 20
        HStack(spacing: 8) {
            if job.phase == .queued || job.phase == .downloading {
                Button {
                    store.cancel(app)
                } label: {
                    ZStack {
                        Circle().stroke(Palette.track, lineWidth: 2.5)
                        if let fraction = job.fraction {
                            Circle()
                                .trim(from: 0, to: fraction)
                                .stroke(Palette.selection, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .animation(Motion.progress, value: fraction)
                        }
                        RoundedRectangle(cornerRadius: 1.5).fill(Palette.selection).frame(width: ring * 0.3, height: ring * 0.3)
                    }
                    .frame(width: ring, height: ring)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(job.phase == .queued ? "Remove \(app.name) from the queue" : "Stop downloading \(app.name)")
                .accessibilityLabel(job.phase == .queued ? "Cancel \(app.name)" : "Stop downloading \(app.name)")
                .accessibilityValue(job.fraction.map { "\(Int($0 * 100)) percent" } ?? job.label)
            } else {
                ProgressView().controlSize(.small).frame(width: ring, height: ring)
            }
            if large || job.phase != .downloading {
                Text(job.progressText ?? "\(job.label)…")
                    .font(.app(large ? .body : .subheadline).monospacedDigit())
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
            }
        }
        .frame(minHeight: large ? 32 : 22)
    }
}
