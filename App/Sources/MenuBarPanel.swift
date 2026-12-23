import AppKit
import SwiftUI

/// The menu bar item: a heart, with the number of waiting updates beside it.
struct MenuBarLabel: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        let count = store.updates.count
        HStack(spacing: 3) {
            Image(systemName: store.jobs.isEmpty ? "heart" : "heart.fill")
            if count > 0 { Text("\(count)").monospacedDigit() }
        }
        .accessibilityLabel(count > 0 ? "Macloving, \(count) updates" : "Macloving")
    }
}

/// What the menu bar item opens: installs in progress, waiting updates, new apps, and a way into the window.
struct MenuBarPanel: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var navigator: Navigator
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let updates = store.updates
        let working = store.jobOrder.compactMap { slug in store.jobs[slug].flatMap { job in store.app(slug).map { ($0, job) } } }
        let fresh = store.apps.filter {
            guard let date = $0.release?.date else { return false }
            return Date().timeIntervalSince(date) < 7 * 24 * 3600
        }.sorted(by: Store.byNewest)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 30, height: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Macloving").font(.app(.headline))
                    CheckedLine(compact: true).font(.app(.subheadline)).lineLimit(1)
                }
                Spacer(minLength: 8)
                if updates.count > 1 {
                    Button("Update All") { store.updateAll() }
                        .buttonStyle(PillButtonStyle(kind: .solid))
                        .disabled(updates.allSatisfy { store.jobs[$0.slug] != nil })
                }
            }
            .padding(14)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if !working.isEmpty {
                        heading("Installing")
                        ForEach(working, id: \.0.id) { app, job in
                            HStack(spacing: 10) {
                                AppIcon(app: app, size: 30)
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(app.name).font(.app(.headline))
                                        Spacer()
                                        Text(job.progressText ?? "\(job.label)…").font(.app(.subheadline).monospacedDigit()).foregroundStyle(Palette.secondaryText)
                                    }
                                    if let fraction = job.fraction {
                                        ProgressView(value: fraction).controlSize(.small)
                                    }
                                }
                                if job.phase == .queued || job.phase == .downloading {
                                    Button { store.cancel(app) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.secondaryText) }
                                        .buttonStyle(.plain)
                                        .help("Cancel")
                                        .accessibilityLabel("Cancel \(app.name)")
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                        }
                    }
                    let waiting = updates.filter { store.jobs[$0.slug] == nil }
                    if !waiting.isEmpty {
                        heading("Updates")
                        ForEach(waiting) { app in
                            HStack(spacing: 10) {
                                AppIcon(app: app, size: 30)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(app.name).font(.app(.headline))
                                    Text(detail(app)).font(.app(.subheadline)).foregroundStyle(Palette.secondaryText).lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                AppActionButton(app: app)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                        }
                    }
                    if working.isEmpty && updates.isEmpty {
                        Label("Everything is up to date", systemImage: "checkmark.circle")
                            .foregroundStyle(Palette.secondaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 12)
                    }
                    if !fresh.isEmpty {
                        heading("New This Week")
                        HStack(spacing: 8) {
                            ForEach(fresh.prefix(6)) { app in
                                Button { show(.app(app.slug)) } label: { AppIcon(app: app, size: 38) }
                                    .buttonStyle(.plain)
                                    .help("\(app.name) \(app.release?.version ?? "")")
                                    .accessibilityLabel(app.name)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.bottom, 6)
                    }
                }
                .padding(8)
            }
            .frame(maxHeight: 380)
            .fixedSize(horizontal: false, vertical: true)

            Divider()
            HStack {
                Button("Open Macloving") { show(nil) }
                Spacer()
                Button("Check Now") { Task { await store.refresh() } }
                    .disabled(store.loading)
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(BarButtonStyle())
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .frame(width: 340)
        .font(.app(.body))
    }

    private func heading(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.app(.subheadline, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(Palette.secondaryText)
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func detail(_ app: CatalogApp) -> String {
        let installed = store.state(of: app).installedApp?.version ?? ""
        if store.isRunning(app) { return "\(installed) → \(app.release?.version ?? "") · Open now" }
        return "\(installed) → \(app.release?.version ?? "")"
    }

    /// Brings the window back (opening it if it was closed), on a page if given.
    private func show(_ route: Route?) {
        openWindow(id: "main")
        NSApp.activate()
        if let route { navigator.go(route) }
    }
}
