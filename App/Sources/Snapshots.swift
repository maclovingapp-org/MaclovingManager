#if DEBUG
import AppKit
import MaclovingKit
import MaclovingOnboarding
import SwiftUI

/// Review screenshots of every page, drawn offscreen (Debug builds only):
/// `open -g -j Macloving.app --args -writeSnapshots <folder> [-snapshotData <folder>] [-snapshotPages 01,09]`.
/// `-snapshotPages` draws only the files whose names start with those numbers.
/// `-snapshotData` holds `catalog.json` and `details/<slug>.json` in the website's formats; without it the
/// public catalog is fetched. Installed apps, one download and the recent updates are sample state, so every
/// page shows its full design. Windows stay transparent and off screen, and the app quits when done.
@MainActor
enum Snapshots {
    static func write(to folder: URL, store: Store, navigator: Navigator) {
        Store.isSnapshotting = true
        // The scene's own window never needs to appear.
        NSApp.windows.forEach { $0.alphaValue = 0; $0.orderOut(nil) }
        Task { @MainActor in
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            await load(store)
            await preloadImages(store)
            let pages: [(String, Route, String?)] = [
                ("01-discover", .discover, nil),
                ("02-all-apps", .allApps, nil),
                ("03-category", .category("productivity"), nil),
                ("04-collections", .collections, nil),
                ("05-collection", .collection("private-by-design"), nil),
                ("06-app-capture", .app("capture"), nil),
                ("07-app-torrentia", .app("torrentia"), nil),
                ("19-app-chatbase", .app("chatbase"), nil),
                ("08-updates", .updates, nil),
                ("09-my-apps", .library, nil),
                ("10-search-popup", .discover, "pdf"),
                ("11-search-results", .search("pdf"), nil),
            ]
            for (name, route, search) in pages {
                for dark in [false, true] {
                    navigator.go(route)
                    if let search { navigator.openSearch(search) } else { navigator.closeSearch() }
                    render(window(store: store, navigator: navigator), size: CGSize(width: 1180, height: 780), dark: dark,
                           to: folder.appendingPathComponent("\(name)-\(dark ? "dark" : "light").png"))
                }
            }
            // The minimum window size.
            for (name, route) in [("12-min-discover", Route.discover), ("13-min-app", .app("capture")),
                                  ("14-min-updates", .updates), ("15-min-my-apps", .library)] {
                navigator.closeSearch()
                navigator.go(route)
                render(window(store: store, navigator: navigator), size: CGSize(width: 900, height: 600), dark: false,
                       to: folder.appendingPathComponent("\(name)-light.png"))
            }
            navigator.go(.discover)
            navigator.openSearch("")
            render(window(store: store, navigator: navigator), size: CGSize(width: 900, height: 600), dark: false,
                   to: folder.appendingPathComponent("17-min-search-light.png"))
            navigator.closeSearch()
            // The same pages with Increase Contrast on.
            for dark in [false, true] {
                navigator.go(.discover)
                render(window(store: store, navigator: navigator), size: CGSize(width: 1180, height: 780), dark: dark, highContrast: true,
                       to: folder.appendingPathComponent("18-high-contrast-\(dark ? "dark" : "light").png"))
            }
            for dark in [false, true] {
                let panel = MenuBarPanel().environmentObject(store).environmentObject(navigator)
                    .background(Palette.adaptive(.white, Palette.rgb(0x161C28)))
                render(panel, size: CGSize(width: 340, height: 520), dark: dark, fitHeight: true,
                       to: folder.appendingPathComponent("16-menu-bar-\(dark ? "dark" : "light").png"))
            }
            NSApp.terminate(nil)
        }
    }

    /// The welcome pages and the About window, light and dark. Drawn here rather than with the kit's
    /// `writeSnapshots`, which brings the app to the front and takes the keyboard from whoever is using this Mac.
    static func writeWelcome(to folder: URL) {
        NSApp.windows.forEach { $0.alphaValue = 0; $0.orderOut(nil) }
        Task { @MainActor in
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (index, name) in ["1-welcome", "2-ready"].enumerated() {
                for dark in [false, true] {
                    let flow = OnboardingFlow(pages: pages(), startAt: index)
                    render(MaclovingOnboardingView(flow: flow, style: MaclovingWelcome.style), size: CGSize(width: 600, height: 500), dark: dark,
                           to: folder.appendingPathComponent("\(name)-\(dark ? "dark" : "light").png"))
                }
            }
            for dark in [false, true] {
                render(MaclovingAboutView().font(.body).background(Color(nsColor: .windowBackgroundColor)), size: CGSize(width: 340, height: 600),
                       dark: dark, fitHeight: true, to: folder.appendingPathComponent("3-about-\(dark ? "dark" : "light").png"))
            }
            NSApp.terminate(nil)
        }
    }

    @OnboardingBuilder
    private static func pages() -> [OnboardingPage] { MaclovingWelcome.pages() }

    private static func window(store: Store, navigator: Navigator) -> some View {
        ContentView()
            // The real window draws the aura through containerBackground; a plain offscreen window needs it here.
            .background(AuraBackground())
            .environmentObject(store)
            .environmentObject(navigator)
    }

    private static func argument(_ name: String) -> String? {
        guard let i = CommandLine.arguments.firstIndex(of: name), i + 1 < CommandLine.arguments.count else { return nil }
        return CommandLine.arguments[i + 1]
    }

    // MARK: Data

    private static func load(_ store: Store) async {
        let decoder = JSONDecoder()
        var catalog: Catalog?
        var details: [String: AppDetails] = [:]
        if let path = argument("-snapshotData") {
            let folder = URL(fileURLWithPath: path)
            catalog = (try? Data(contentsOf: folder.appendingPathComponent("catalog.json"))).flatMap { try? decoder.decode(Catalog.self, from: $0) }
            let files = (try? FileManager.default.contentsOfDirectory(at: folder.appendingPathComponent("details"), includingPropertiesForKeys: nil)) ?? []
            for file in files where file.pathExtension == "json" {
                if let data = try? Data(contentsOf: file), let value = try? decoder.decode(AppDetails.self, from: data) {
                    details[file.deletingPathExtension().lastPathComponent] = value
                }
            }
        }
        if catalog == nil {
            Store.isSnapshotting = false
            await store.refresh()
            Store.isSnapshotting = true
            catalog = Catalog(apps: store.apps, categories: store.categories, collections: store.collections)
            for app in store.apps { await store.loadDetails(app) }
            details = store.details
        }
        guard let catalog else { return }

        // Sample state: some apps installed (three with updates), Torrentia downloading, two recent updates.
        let versions: [String: String] = [
            "capture": "2.1.0", "torrentia": "2.2.0", "transcode": "3.0.0", "insomnia": "1.1.1", "clipboardpop": "1.0.1",
            "nasguy": "2.5.2", "typio": "2.1.0", "macloving-manager": "3.0.0", "maestropdf": "1.0.0",
        ]
        var installed: [InstalledApp] = []
        var info: [URL: Store.FileInfo] = [:]
        for (index, app) in catalog.apps.enumerated() {
            guard let version = versions[app.slug] else { continue }
            let url = URL(fileURLWithPath: "/Applications/\(app.name).app")
            let bundleId = app.slug == "macloving-manager" ? "com.macloving.manager" : "com.macloving.\(app.slug)"
            installed.append(InstalledApp(url: url, bundleId: bundleId, version: version, names: [app.name.lowercased()]))
            info[url] = Store.FileInfo(size: Int64((app.release?.sizeBytes ?? 5_000_000) * 2 + index * 310_000),
                                      lastOpened: Date().addingTimeInterval(-Double(index * 3) * 3600))
        }
        let jobs = [
            "torrentia": Store.Job(phase: .downloading, received: 6_100_000, expected: 14_573_955),
            "nasguy": Store.Job(phase: .downloading, received: 1_900_000, expected: 9_800_000),
            "typio": Store.Job(phase: .updating),
            "maestropdf": Store.Job(phase: .queued),
        ]
        let recent = [UpdateRecord(slug: "nasguy", version: "2.5.2", date: Date().addingTimeInterval(-3 * 3600)),
                      UpdateRecord(slug: "typio", version: "2.1.0", date: Date().addingTimeInterval(-26 * 3600))]
        store.loadForSnapshots(catalog: catalog, details: details, installed: installed, jobs: jobs, recent: recent, fileInfo: info)
    }

    private static func preloadImages(_ store: Store) async {
        var urls = store.apps.compactMap { store.iconURL($0) }
        urls += store.apps.compactMap { store.resolve($0.preview?.src) }
        for details in store.details.values { urls += details.screenshots.compactMap { store.resolve($0.src) } }
        await ImageCache.shared.preload(urls)
    }

    // MARK: Drawing

    private static func render<V: View>(_ view: V, size: CGSize, dark: Bool, highContrast: Bool = false, fitHeight: Bool = false, to url: URL) {
        if let only = argument("-snapshotPages"),
           !only.split(separator: ",").contains(where: { url.lastPathComponent.hasPrefix($0) }) { return }
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        Palette.increaseContrast = highContrast
        defer { Palette.increaseContrast = nil }
        let hosting = NSHostingView(rootView: view.font(.app(.body)).environment(\.colorScheme, dark ? .dark : .light))
        hosting.appearance = appearance
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -30000, y: -30000), size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        window.alphaValue = 0
        window.contentView = hosting
        if fitHeight {
            window.setContentSize(CGSize(width: size.width, height: min(size.height, hosting.fittingSize.height)))
        }
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        let target = window.contentView?.superview ?? hosting
        target.layoutSubtreeIfNeeded()
        if let rep = target.bitmapImageRepForCachingDisplay(in: target.bounds) {
            target.cacheDisplay(in: target.bounds, to: rep)
            // Saved in sRGB, not the display's colour space, so the images show the true colours anywhere.
            let output = rep.converting(to: .sRGB, renderingIntent: .default) ?? rep
            try? output.representation(using: .png, properties: [:])?.write(to: url)
        }
        window.orderOut(nil)
        window.close()
    }
}
#endif
