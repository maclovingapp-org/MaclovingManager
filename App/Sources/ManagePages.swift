import AppKit
import SwiftUI

// MARK: Updates

/// Waiting updates with what each one brings, progress while they install, the automatic-update and menu bar
/// options, and what was updated recently. Update All is the page's main action, in the top bar.
struct UpdatesPage: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    @AppStorage(Store.Keys.autoUpdate) private var autoUpdate = false
    @AppStorage(Store.Keys.showMenuBarExtra) private var showMenuBar = false

    var body: some View {
        let updates = store.updates
        Page {
            VStack(alignment: .leading, spacing: 6) {
                Text("Updates").displayFont(.title).accessibilityAddTraits(.isHeader)
                CheckedLine()
            }

            Panel {
                VStack(alignment: .leading, spacing: 12) {
                    OptionRow(title: "Update apps automatically",
                              detail: "Macloving installs updates for apps that aren't open, and updates open apps after you quit them. It checks every few hours while it's running.",
                              isOn: $autoUpdate)
                        .onChange(of: autoUpdate) { _, on in
                            if on { Notifier.requestPermission(); store.autoUpdateIfEnabled() }
                        }
                    Divider()
                    OptionRow(title: "Show Macloving in the menu bar",
                              detail: "See updates and installs from the menu bar. Macloving keeps running after you close its window.",
                              isOn: $showMenuBar)
                }
            }

            if updates.isEmpty {
                EmptyState(symbol: "checkmark.circle", title: "Everything is up to date",
                           message: store.installedApps.isEmpty ? "Install an app and its updates appear here." : nil) {
                    Button("Check Now") { Task { await store.refresh() } }
                        .disabled(store.loading)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(updates.enumerated()), id: \.element.id) { index, app in
                        if index > 0 { Divider().padding(.leading, 56 + 16) }
                        UpdateRow(app: app)
                    }
                }
            }

            let recent = store.recentUpdates.compactMap { record in store.app(record.slug).map { (record, $0) } }
            if !recent.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Recently Updated")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12)], spacing: 12) {
                        ForEach(recent.prefix(9), id: \.0.id) { record, app in
                            HStack(spacing: 10) {
                                AppIcon(app: app, size: 34)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(app.name).font(.app(.headline)).lineLimit(1)
                                    Text("\(record.version) · \(record.date.formatted(.relative(presentation: .named)))").font(.app(.subheadline)).foregroundStyle(Palette.secondaryText).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .background(Palette.panelFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .clickableCell(label: "\(app.name) \(record.version), updated") { navigator.go(.app(app.slug)) }
                        }
                    }
                }
            }
        }
    }
}

/// "3 available · 29.1 MB · Checked 2 minutes ago", kept current every minute.
struct CheckedLine: View {
    @EnvironmentObject private var store: Store
    /// In the menu bar panel: the time of the last check only when nothing is waiting, so the line fits.
    var compact = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            Text(text)
                .foregroundStyle(Palette.secondaryText)
        }
    }

    private var text: String {
        var parts: [String] = []
        let count = store.updates.count
        if count > 0 {
            parts.append(count == 1 ? "1 available" : "\(count) available")
            parts.append(ByteCountFormatter.string(fromByteCount: store.updatesSize, countStyle: .file))
        }
        if store.loading {
            parts.append("Checking…")
        } else if let checked = store.lastChecked, !compact || count == 0 {
            parts.append(Date().timeIntervalSince(checked) < 60 ? "Checked just now" : "Checked \(checked.formatted(.relative(presentation: .named)))")
        }
        return parts.joined(separator: " · ")
    }
}

/// One waiting update: versions, size and date, what's new since the installed version, progress, and buttons.
struct UpdateRow: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    let app: CatalogApp

    var body: some View {
        let installed = store.state(of: app).installedApp?.version ?? ""
        let notes = (store.details[app.slug]?.versions(newerThan: installed) ?? []).flatMap { $0.lines(for: app.name) }
        HStack(alignment: .top, spacing: 16) {
            AppIcon(app: app, size: 56)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(app.name).displayFont(.title3)
                    Text(meta(installed)).font(.app(.subheadline)).foregroundStyle(Palette.secondaryText)
                }
                if !notes.isEmpty {
                    NoteList(lines: notes, limit: 3)
                } else if let summary = app.releaseNote {
                    Text(summary).fixedSize(horizontal: false, vertical: true)
                }
                if let job = store.jobs[app.slug], let fraction = job.fraction {
                    HStack(spacing: 10) {
                        ProgressView(value: fraction).frame(maxWidth: 360)
                        Text(job.progressText ?? "").font(.app(.subheadline).monospacedDigit()).foregroundStyle(Palette.secondaryText)
                    }
                    .accessibilityElement(children: .combine)
                } else if store.isRunning(app) {
                    Label("\(app.name) is open. Updating quits it and opens it again.", systemImage: "info.circle")
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryText)
                } else if store.isThisApp(app) {
                    Label("Macloving updates itself and restarts.", systemImage: "info.circle")
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryText)
                }
            }
            Spacer(minLength: 12)
            AppActionButton(app: app)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .contextMenu { AppMenuItems(app: app) }
        .task(id: app.release?.version) { await store.loadDetails(app) }
    }

    private func meta(_ installed: String) -> String {
        var parts: [String] = []
        if let release = app.release {
            parts.append("\(installed) → \(release.version)")
            parts.append(ByteCountFormatter.string(fromByteCount: Int64(release.sizeBytes), countStyle: .file))
            if let date = release.date { parts.append(date.formatted(.dateTime.day().month(.abbreviated))) }
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: My Apps

/// What's on this Mac, as a list with an inset details panel.
struct LibraryPage: View {
    enum Sort: String, CaseIterable { case name = "Name", opened = "Recently Opened", size = "Size" }

    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    @AppStorage("librarySort") private var sort: Sort = .name
    @State private var selection: String?
    @State private var listWidth: CGFloat = 600

    var body: some View {
        let apps = shownApps
        let columns: LibraryRow.Columns = listWidth > 540 ? .sizeAndOpened : listWidth > 400 ? .size : .none
        VStack(alignment: .leading, spacing: 16) {
            Text("My Apps").displayFont(.title).accessibilityAddTraits(.isHeader)
                .padding(.horizontal, Metrics.pageInset)
                .padding(.top, 26)

            // The summary and the sort order share a line, as on All Apps.
            HStack(spacing: 12) {
                Text(summary).foregroundStyle(Palette.secondaryText)
                Spacer(minLength: 12)
                Picker("Sort by", selection: $sort) {
                    ForEach(Sort.allCases, id: \.self) { Text($0.rawValue) }
                }
                .fixedSize()
            }
            .padding(.horizontal, Metrics.pageInset)

            if apps.isEmpty {
                EmptyState(symbol: "macwindow", title: "No Macloving apps on this Mac yet",
                           message: "Apps you install from Macloving appear here.") {
                    Button("Discover Apps") { navigator.select(.discover) }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    List(selection: $selection) {
                        ForEach(apps) { app in
                            LibraryRow(app: app, info: store.state(of: app).installedApp.flatMap { store.fileInfo[$0.url] }, columns: columns)
                                .tag(app.slug)
                                .contextMenu { AppMenuItems(app: app) }
                        }
                    }
                    .listStyle(.inset)
                    .scrollContentBackground(.hidden)
                    .tint(Palette.accentFill)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
                    .contextMenu(forSelectionType: String.self) { _ in } primaryAction: { slugs in
                        if let slug = slugs.first { navigator.go(.app(slug)) }
                    }
                    .accessibilityLabel("Apps on this Mac")

                    LibraryInspector(app: selection.flatMap { store.app($0) })
                        .frame(width: 270)
                }
                .padding(.leading, Metrics.pageInset - 14)
                .padding(.trailing, 12)
                .padding(.bottom, 12)
            }
        }
        .onAppear {
            store.loadFileInfo()
            #if DEBUG
            // Review screenshots show a selected row and the filled details panel.
            if Store.isSnapshotting { selection = "capture" }
            #endif
        }
        .onChange(of: store.installed) { _, _ in store.loadFileInfo() }
    }

    private var shownApps: [CatalogApp] {
        let apps = store.installedApps
        func info(_ app: CatalogApp) -> Store.FileInfo? { store.state(of: app).installedApp.flatMap { store.fileInfo[$0.url] } }
        switch sort {
        case .name: return apps
        case .opened: return apps.sorted { (info($0)?.lastOpened ?? .distantPast) > (info($1)?.lastOpened ?? .distantPast) }
        case .size: return apps.sorted { (info($0)?.size ?? 0) > (info($1)?.size ?? 0) }
        }
    }

    private var summary: String {
        let installed = store.installedApps
        let total = installed.compactMap { store.state(of: $0).installedApp.flatMap { store.fileInfo[$0.url]?.size } }.reduce(0, +)
        let count = installed.count == 1 ? "1 app on this Mac" : "\(installed.count) apps on this Mac"
        return total > 0 ? "\(count) · \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))" : count
    }
}

/// A row in My Apps: icon, name and version, then size and last opened when there's room, and the app's button.
struct LibraryRow: View {
    @EnvironmentObject private var store: Store
    let app: CatalogApp
    let info: Store.FileInfo?
    /// The same for every row, chosen from the list's width, so names keep their room and columns line up.
    var columns: Columns = .sizeAndOpened
    @Environment(\.backgroundProminence) private var prominence

    enum Columns { case none, size, sizeAndOpened }

    /// White on the blue of a selected row, slate otherwise.
    private var detailColor: Color { prominence == .increased ? .white : Palette.secondaryText }

    var body: some View {
        HStack(spacing: 12) {
            AppIcon(app: app, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name).font(.app(.headline)).lineLimit(1)
                Text(version).font(.app(.subheadline)).foregroundStyle(detailColor).lineLimit(1)
            }
            Spacer(minLength: 8)
            if columns != .none {
                column(info?.size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "", width: 70)
            }
            if columns == .sizeAndOpened {
                column(opened, width: 110)
            }
            AppActionButton(app: app)
                // Wide enough for "Updating…" with its spinner, so the columns stay in line while apps install.
                .frame(minWidth: 92, alignment: .trailing)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func column(_ text: String, width: CGFloat) -> some View {
        Text(text)
            .font(.app(.subheadline).monospacedDigit())
            .foregroundStyle(detailColor)
            .lineLimit(1)
            .frame(width: width, alignment: .trailing)
    }

    private var version: String {
        switch store.state(of: app) {
        case let .installed(copy): return "Version \(copy.version)"
        case let .updateAvailable(copy): return "\(copy.version) → \(app.release?.version ?? "")"
        default: return app.release.map { "Version \($0.version)" } ?? ""
        }
    }

    private var opened: String {
        guard let date = info?.lastOpened else { return "" }
        return date.formatted(.relative(presentation: .named))
    }
}

/// The selected app's details, in the Macloving inspector style: one inset rounded flat panel beside the list.
struct LibraryInspector: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    let app: CatalogApp?

    var body: some View {
        Group {
            if let app {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        AppIcon(app: app, size: 72)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(app.name).displayFont(size: 30).lineLimit(2)
                            Text(app.tagline).foregroundStyle(Palette.secondaryText).fixedSize(horizontal: false, vertical: true)
                        }
                        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
                            ForEach(rows(app), id: \.label) { row in
                                GridRow {
                                    Text(row.label).foregroundStyle(Palette.secondaryText)
                                    Text(row.value).lineLimit(2).truncationMode(.middle)
                                }
                            }
                        }
                        .font(.app(.subheadline))
                        VStack(spacing: 8) {
                            AppActionButton(app: app, size: .large)
                                .frame(maxWidth: .infinity)
                            if let copy = store.state(of: app).installedApp {
                                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([copy.url]) }
                                    .frame(maxWidth: .infinity)
                            }
                            Button("Show in Store") { navigator.go(.app(app.slug)) }
                                .frame(maxWidth: .infinity)
                        }
                        .controlSize(.large)
                        if store.state(of: app).installedApp != nil, !store.isThisApp(app) {
                            Button("Move to Trash…", role: .destructive) { navigator.removing = app }
                                .controlSize(.large)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 6)
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "macwindow")
                        .font(.system(size: 30))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                    Text("No app selected").font(.app(.headline))
                    Text("Select an app to see its details.")
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxHeight: .infinity)
        .background(Palette.panelFill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Details")
    }

    private func rows(_ app: CatalogApp) -> [(label: String, value: String)] {
        var rows: [(String, String)] = []
        if let copy = store.state(of: app).installedApp {
            rows.append(("Version", copy.version + (copy.version.isOlderVersion(than: app.release?.version ?? "") ? " (\(app.release!.version) available)" : "")))
            rows.append(("Location", copy.url.deletingLastPathComponent().path))
            if let size = store.fileInfo[copy.url]?.size {
                rows.append(("Size", ByteCountFormatter.string(fromByteCount: size, countStyle: .file)))
            }
            if let opened = store.fileInfo[copy.url]?.lastOpened {
                rows.append(("Opened", opened.formatted(date: .abbreviated, time: .shortened)))
            }
        } else {
            if let release = app.release {
                rows.append(("Version", release.version))
                rows.append(("Size", ByteCountFormatter.string(fromByteCount: Int64(release.sizeBytes), countStyle: .file)))
            }
        }
        if let category = app.categorySlug.flatMap({ store.category($0) }) {
            rows.append(("Category", category.name))
        }
        return rows
    }
}

/// A setting: title and explanation on the leading side, its switch on the trailing edge.
struct OptionRow: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(.headline))
                Text(detail).foregroundStyle(Palette.secondaryText).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .accessibilityHint(detail)
        }
    }
}
