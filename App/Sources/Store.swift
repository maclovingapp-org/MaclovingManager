import AppKit
import Combine
import Foundation
import MaclovingKit
import UserNotifications

/// Everything the window shows: the catalog, the apps on this Mac, and the install queue.
@MainActor
final class Store: ObservableObject {
    enum State {
        case comingSoon
        case available
        case installed(InstalledApp)
        case updateAvailable(InstalledApp)

        var installedApp: InstalledApp? {
            switch self {
            case let .installed(app), let .updateAvailable(app): return app
            default: return nil
            }
        }
    }

    /// One app in the install queue: waiting its turn, downloading (with bytes so far), installing or removing.
    struct Job: Equatable {
        enum Phase: Equatable { case queued, downloading, installing, updating, removing }

        var phase: Phase
        var received: Int64 = 0
        var expected: Int64 = 0

        /// 0…1 while downloading with a known size, else nil.
        var fraction: Double? {
            phase == .downloading && expected > 0 ? min(1, Double(received) / Double(expected)) : nil
        }

        var label: String {
            switch phase {
            case .queued: return "Waiting"
            case .downloading: return "Downloading"
            case .installing: return "Installing"
            case .updating: return "Updating"
            case .removing: return "Removing"
            }
        }

        /// "6.1 of 14.6 MB", while downloading with a known size.
        var progressText: String? {
            guard phase == .downloading, expected > 0 else { return nil }
            let format = ByteCountFormatStyle(style: .file)
            return "\(received.formatted(format)) of \(expected.formatted(format))"
        }
    }

    /// Size on disk and when an installed app was last opened, for My Apps.
    struct FileInfo: Equatable {
        var size: Int64?
        var lastOpened: Date?
    }

    /// Settings, in UserDefaults (the Settings window and menu bar read the same keys with @AppStorage).
    enum Keys {
        static let autoUpdate = "autoUpdate"
        static let showMenuBarExtra = "showMenuBarExtra"
        static let recentUpdates = "recentUpdates"
    }

    /// The website, or a test server set with `defaults write com.macloving.manager MaclovingBaseURL <url>`.
    static var baseURL: URL {
        UserDefaults.standard.string(forKey: "MaclovingBaseURL").flatMap(URL.init(string:))
            ?? URL(string: "https://macloving.app")!
    }

    /// While drawing review snapshots (Debug), nothing loads, scans or installs on its own.
    static var isSnapshotting = false

    /// How often a running Macloving checks for new apps and updates on its own.
    static let checkInterval: TimeInterval = 4 * 60 * 60

    @Published private(set) var apps: [CatalogApp] = [] { didSet { matchInstalled() } }
    @Published private(set) var categories: [Catalog.Category] = []
    @Published private(set) var collections: [Catalog.Collection] = []
    @Published private(set) var installed: [InstalledApp] = [] { didSet { if installed != oldValue { matchInstalled() } } }
    /// The copy on this Mac of each catalog app, by slug. Worked out when either list changes: pages ask many times.
    private var copies: [String: InstalledApp] = [:]
    /// Whether an app found by name is one of ours (reads its signature), remembered per copy.
    private var ours: [InstalledApp: Bool] = [:]
    /// The install queue by slug: what's happening to each app right now.
    @Published private(set) var jobs: [String: Job] = [:]
    /// The order apps were added to the queue, for the menu bar and Updates.
    @Published private(set) var jobOrder: [String] = []
    /// Each app page's details and release history, by slug, once loaded.
    @Published private(set) var details: [String: AppDetails] = [:]
    @Published private(set) var fileInfo: [URL: FileInfo] = [:]
    @Published private(set) var recentUpdates: [UpdateRecord] = []
    @Published private(set) var lastChecked: Date?
    @Published private(set) var loading = false
    @Published var error: String?
    /// Why the catalog couldn't load, while there's nothing loaded to show instead.
    @Published private(set) var loadFailure: String?
    /// The window's navigation, for the scripted tests and the menu bar.
    weak var navigator: Navigator?

    let baseURL: URL
    /// This app updates itself through Sparkle, not by replacing itself while running.
    private let updateSelf: () -> Void
    private var watchers: Set<AnyCancellable> = []
    private lazy var queue = InstallQueue(
        work: { [weak self] in await self?.run($0) },
        whenIdle: { [weak self] in self?.updateSelfIfWaiting() }
    )
    /// Update All includes this app: it goes last, because updating it quits it and would stop the other installs.
    private var updateSelfWhenIdle = false
    /// Apps queued by automatic updates, so a notification can say what changed.
    private var automatic: Set<String> = []
    private var backoff = AutoUpdateBackoff(wait: Store.checkInterval)
    private var detailsLoadedAt: [String: Date] = [:]
    private var backgroundChecks: Task<Void, Never>?

    init(baseURL: URL, updateSelf: @escaping () -> Void) {
        self.baseURL = baseURL
        self.updateSelf = updateSelf
        recentUpdates = Self.loadRecentUpdates()
        // Apps installed or removed elsewhere (Finder, the website) show up when the window comes back.
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.scanInstalled() }
            .store(in: &watchers)
        // An app that was open quits: an automatic update that waited for it can go ahead.
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)
            .filter { note in
                // Only a Macloving app can have been waited for; every other app quitting is of no interest.
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                return app?.bundleIdentifier?.lowercased().hasPrefix("com.macloving.") ?? false
            }
            .sink { [weak self] _ in self?.autoUpdateIfEnabled() }
            .store(in: &watchers)
        // Hidden half-installed copies from an install that was cut off.
        Task.detached(priority: .utility) { Installer.folders.forEach { AppReplace.removeLeftovers(in: $0) } }
        #if DEBUG
        listenForTestCommands()
        #endif
    }

    #if DEBUG
    /// Lets scripted tests press the same buttons without the window in front:
    /// a distributed notification "com.macloving.manager.test" whose object is
    /// "section:<Discover|All Apps|Collections|Library|Updates>", "category:<slug>", "collection:<slug>",
    /// "app:<slug>", "search:<text>" (opens the search popup with the text), "results:<text>", "closeSearch",
    /// "back", "install:<slug>", "cancel:<slug>", "getCollection:<slug>" or "updateAll". Debug builds only.
    private func listenForTestCommands() {
        DistributedNotificationCenter.default().publisher(for: Notification.Name("com.macloving.manager.test"))
            .compactMap { $0.object as? String }
            .receive(on: RunLoop.main)
            .sink { [weak self] command in
                guard let self else { return }
                let parts = command.split(separator: ":", maxSplits: 1).map(String.init)
                let argument = parts.count > 1 ? parts[1] : ""
                switch parts[0] {
                case "section":
                    let items: [String: SidebarItem] = ["Discover": .discover, "All Apps": .allApps, "Collections": .collections,
                                                        "Library": .library, "My Apps": .library, "Updates": .updates]
                    if let item = items[argument] { self.navigator?.select(item) }
                case "category": self.navigator?.select(.category(argument))
                case "collection": self.navigator?.go(.collection(argument))
                case "app": self.navigator?.go(.app(argument))
                case "search": self.navigator?.openSearch(argument)
                case "results": self.navigator?.showResults(argument)
                case "closeSearch": self.navigator?.closeSearch()
                case "back": self.navigator?.back()
                case "confirmRemove": self.navigator?.removing = self.app(argument)
                case "activate": NSApp.activate(ignoringOtherApps: true); NSApp.windows.first { $0.isVisible }?.makeKeyAndOrderFront(nil)
                case "install": if let app = self.app(argument) { self.enqueue(app) }
                case "cancel": if let app = self.app(argument) { self.cancel(app) }
                case "getCollection": if let collection = self.collection(argument) { self.installMissing(in: collection) }
                case "updateAll": self.updateAll()
                default: break
                }
            }
            .store(in: &watchers)
    }
    #endif

    // MARK: Loading

    func refresh() async {
        guard !Self.isSnapshotting else { return }
        loading = true
        defer { loading = false }
        scanInstalled()
        do {
            let catalog: Catalog = try await get("catalog")
            apps = catalog.apps
            categories = catalog.categories ?? []
            collections = catalog.collections ?? []
            loadFailure = nil
            lastChecked = Date()
        } catch {
            if apps.isEmpty {
                // Nothing to show: the window says so in place, with Try Again.
                loadFailure = error.localizedDescription
            } else {
                // Keep what's on screen and say the refresh failed.
                self.error = "Couldn't refresh the apps from Macloving. \(error.localizedDescription)"
            }
        }
        autoUpdateIfEnabled()
    }

    /// Checks again every few hours while Macloving runs (the menu bar keeps it running with no window).
    func startBackgroundChecks() {
        guard backgroundChecks == nil, !Self.isSnapshotting else { return }
        backgroundChecks = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.checkInterval))
                guard let self, !Task.isCancelled else { return }
                await self.refresh()
            }
        }
    }

    /// An app's details and release history for its page and its update notes. Servers without the details
    /// endpoint still give the release history.
    func loadDetails(_ app: CatalogApp, force: Bool = false) async {
        if !force, let loaded = detailsLoadedAt[app.slug], Date().timeIntervalSince(loaded) < 600 { return }
        do {
            details[app.slug] = try await get("apps/\(app.slug)") as AppDetails
            detailsLoadedAt[app.slug] = Date()
        } catch {
            if let feed: ReleaseFeed = try? await get("apps/\(app.slug)/releases") {
                details[app.slug] = AppDetails(history: feed.versions)
                detailsLoadedAt[app.slug] = Date()
            }
        }
    }

    func scanInstalled() {
        guard !Self.isSnapshotting else { return }
        installed = Installer.scan()
    }

    /// Size on disk and last opened for each installed app, worked out off the main thread.
    func loadFileInfo() {
        let urls = installed.map(\.url).filter { fileInfo[$0]?.size == nil }
        guard !urls.isEmpty else { return }
        Task.detached(priority: .utility) {
            var found: [URL: FileInfo] = [:]
            for url in urls {
                found[url] = FileInfo(size: Installer.sizeOnDisk(url), lastOpened: Installer.lastOpened(url))
            }
            await MainActor.run { [found] in self.fileInfo.merge(found) { _, new in new } }
        }
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/v1/\(path)"))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Installer.Failure(message: "The server answered \(status).") }
        return try JSONDecoder().decode(T.self, from: data)
    }

    // MARK: What each app is

    /// The copy on this Mac: by its Macloving bundle ID (any letter case, as in com.macloving.Notlet), else by
    /// name, for copies from before the app moved to Macloving (they're replaced by the Macloving one on update).
    /// Another developer's app with the same name never counts (see `AppVerify.isOurs`).
    func installedCopy(of app: CatalogApp) -> InstalledApp? { copies[app.slug] }

    private func matchInstalled() {
        ours = ours.filter { installed.contains($0.key) }
        copies = [:]
        for app in apps {
            copies[app.slug] = AppVerify.installedCopy(slug: app.slug, name: app.name, in: installed) { copy in
                if let known = ours[copy] { return known }
                let mine = AppVerify.isOurs(copy)
                ours[copy] = mine
                return mine
            }
        }
    }

    func state(of app: CatalogApp) -> State {
        if let copy = installedCopy(of: app) {
            // An update this macOS can't open is not offered: it would replace an app that works.
            if let release = app.release, release.runs(on: AppVerify.currentMacOS), copy.version.isOlderVersion(than: release.version) {
                return .updateAvailable(copy)
            }
            return .installed(copy)
        }
        return app.release == nil ? .comingSoon : .available
    }

    func isThisApp(_ app: CatalogApp) -> Bool {
        app.slug == "macloving-manager" || state(of: app).installedApp?.bundleId == Bundle.main.bundleIdentifier
    }

    /// Whether the installed copy is open now (updating it quits and reopens it).
    func isRunning(_ app: CatalogApp) -> Bool {
        guard let copy = state(of: app).installedApp, !isThisApp(app) else { return false }
        return Installer.isRunning(copy.bundleId)
    }

    func resolve(_ address: String?) -> URL? {
        address.flatMap { URL(string: $0, relativeTo: baseURL)?.absoluteURL }
    }

    func iconURL(_ app: CatalogApp) -> URL? { resolve(app.icon) }

    func app(_ slug: String) -> CatalogApp? { apps.first { $0.slug == slug } }
    func category(_ slug: String) -> Catalog.Category? { categories.first { $0.slug == slug } }
    func collection(_ slug: String) -> Catalog.Collection? { collections.first { $0.slug == slug } }

    var installedApps: [CatalogApp] { apps.filter { state(of: $0).installedApp != nil }.sorted(by: Self.byName) }

    var updates: [CatalogApp] {
        apps.filter { if case .updateAvailable = state(of: $0) { return true } else { return false } }.sorted(by: Self.byName)
    }

    /// Total download size of every waiting update.
    var updatesSize: Int64 { updates.reduce(0) { $0 + Int64($1.release?.sizeBytes ?? 0) } }

    func newest(_ limit: Int) -> [CatalogApp] { CatalogSearch.newest(apps, limit: limit) }
    var featured: [CatalogApp] { CatalogSearch.featured(apps) }

    func apps(inCategory slug: String?) -> [CatalogApp] {
        guard let slug else { return apps }
        return apps.filter { $0.categorySlug == slug }
    }

    func apps(inCollection collection: Catalog.Collection) -> [CatalogApp] {
        collection.appSlugs.compactMap { app($0) }
    }

    /// The collections an app belongs to, for its page.
    func collections(containing app: CatalogApp) -> [Catalog.Collection] {
        collections.filter { $0.appSlugs.contains(app.slug) }
    }

    /// Apps in the same category, then apps that share a collection, for "You Might Also Like".
    func related(to app: CatalogApp, limit: Int = 6) -> [CatalogApp] {
        let sameCategory = apps.filter { $0.slug != app.slug && $0.categorySlug == app.categorySlug }
        let shared = Set(collections(containing: app).flatMap(\.appSlugs))
        let sameCollection = apps.filter { $0.slug != app.slug && shared.contains($0.slug) && $0.categorySlug != app.categorySlug }
        return Array((sameCategory + sameCollection).prefix(limit))
    }

    /// The apps of a collection that aren't on this Mac yet and can be installed now.
    func missing(in collection: Catalog.Collection) -> [CatalogApp] {
        apps(inCollection: collection).filter { state(of: $0).installedApp == nil && $0.release != nil }
    }

    func searchResults(_ text: String) -> SearchResults {
        CatalogSearch.search(text, apps: apps, categories: categories, collections: collections)
    }

    static func byName(_ a: CatalogApp, _ b: CatalogApp) -> Bool { CatalogSearch.byName(a, b) }
    static func byNewest(_ a: CatalogApp, _ b: CatalogApp) -> Bool { CatalogSearch.byNewest(a, b) }

    /// What an app's main button does right now.
    enum Action: Equatable {
        case working(String)
        case comingSoon
        case install
        case open
        case update
    }

    func action(for app: CatalogApp) -> Action {
        if let job = jobs[app.slug] { return .working(job.label) }
        switch state(of: app) {
        case .comingSoon: return .comingSoon
        case .available: return .install
        case .installed: return .open
        case .updateAvailable: return .update
        }
    }

    func perform(_ action: Action, on app: CatalogApp) {
        switch action {
        case .install, .update: enqueue(app)
        case .open: launch(app)
        case .working, .comingSoon: break
        }
    }

    // MARK: Actions

    func openPage(_ app: CatalogApp) {
        if let url = URL(string: app.pageUrl), ["https", "http"].contains(url.scheme?.lowercased()) { NSWorkspace.shared.open(url) }
    }

    func launch(_ app: CatalogApp) {
        guard let copy = state(of: app).installedApp else { return }
        NSWorkspace.shared.openApplication(at: copy.url, configuration: .init())
    }

    // MARK: Install queue

    /// Adds an app to the install queue (new install or update). Up to three apps install at once
    /// (`InstallQueue.limit`); the rest wait in order.
    func enqueue(_ app: CatalogApp, automatically: Bool = false) {
        if isThisApp(app) {
            if !automatically { updateSelf() }
            return
        }
        guard let release = app.release, jobs[app.slug] == nil else { return }
        guard release.runs(on: AppVerify.currentMacOS) else {
            if !automatically { report("\(app.name) needs macOS \(release.minMacOS) or later.") }
            return
        }
        if automatically { automatic.insert(app.slug) }
        jobs[app.slug] = Job(phase: .queued)
        jobOrder.append(app.slug)
        queue.add(app.slug)
    }

    /// Takes an app out of the queue, or stops its download. An install that has started copying finishes.
    func cancel(_ app: CatalogApp) {
        if queue.removeWaiting(app.slug) {
            automatic.remove(app.slug)
            finish(app.slug)
        } else if let phase = jobs[app.slug]?.phase, phase == .queued || phase == .downloading {
            queue.stop(app.slug)
        }
    }

    /// Updates every app with a newer version (this app last, through Sparkle, once the others are done).
    func updateAll() {
        let pending = updates
        for app in pending where !isThisApp(app) { enqueue(app) }
        if pending.contains(where: isThisApp) {
            updateSelfWhenIdle = true
            if queue.isIdle { updateSelfIfWaiting() }
        }
    }

    /// An app is being swapped or removed right now: quitting would leave it half done (or closed for good).
    var isReplacingApps: Bool { jobs.values.contains { [.installing, .updating, .removing].contains($0.phase) } }

    private func updateSelfIfWaiting() {
        guard updateSelfWhenIdle else { return }
        updateSelfWhenIdle = false
        updateSelf()
    }

    /// Installs the apps of a collection that aren't on this Mac yet.
    func installMissing(in collection: Catalog.Collection) {
        for app in missing(in: collection) { enqueue(app) }
    }

    /// Kept for callers that wait: queues the app and returns when its turn is over.
    func install(_ app: CatalogApp) async {
        enqueue(app)
        while jobs[app.slug] != nil { try? await Task.sleep(for: .milliseconds(200)) }
    }

    private func run(_ slug: String) async {
        guard let app = app(slug), let release = app.release else { finish(slug); return }
        let existing = state(of: app).installedApp
        do {
            jobs[slug]?.phase = .downloading
            let url = baseURL.appendingPathComponent("api/v1/updates/\(app.slug)/\(release.id)")
            var lastShown = Date.distantPast
            let file = try await Installer.download(url, size: Int64(release.sizeBytes)) { [weak self] received, expected in
                // Several times a second at most, so a fast download doesn't flood the window with redraws.
                let now = Date()
                guard now.timeIntervalSince(lastShown) > 0.15 || received == expected else { return }
                lastShown = now
                Task { @MainActor in
                    guard self?.jobs[slug]?.phase == .downloading else { return }
                    self?.jobs[slug]?.received = received
                    self?.jobs[slug]?.expected = expected
                }
            }
            if Task.isCancelled {
                try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
                throw CancellationError()
            }
            jobs[slug]?.phase = existing == nil ? .installing : .updating
            _ = try await Installer.install(file, .init(slug: slug, name: app.name, version: release.version, installedVersion: existing?.version),
                                            replacing: existing)
            backoff.succeeded(slug)
            if existing != nil { record(UpdateRecord(slug: slug, version: release.version, date: Date())) }
            if automatic.contains(slug) { Notifier.post(title: "\(app.name) updated", body: "Version \(release.version) is installed.") }
        } catch is CancellationError {
            // Cancelled from its button: nothing to say.
            if automatic.contains(slug) { backoff.failed(slug, release: release.id) }
        } catch {
            if automatic.contains(slug) { backoff.failed(slug, release: release.id) }
            if !automatic.contains(slug) { report("\(app.name): \(error.localizedDescription)") }
        }
        automatic.remove(slug)
        finish(slug)
        scanInstalled()
        fileInfo = fileInfo.filter { url, _ in installed.contains { $0.url == url } && url != existing?.url }
    }

    /// Several installs can fail together (no connection, say): the alert lists them all.
    private func report(_ message: String) {
        error = error.map { "\($0)\n\(message)" } ?? message
    }

    private func finish(_ slug: String) {
        jobs[slug] = nil
        jobOrder.removeAll { $0 == slug }
    }

    /// With automatic updates on, queues every update whose app isn't open (open apps wait until they quit).
    func autoUpdateIfEnabled() {
        guard UserDefaults.standard.bool(forKey: Keys.autoUpdate), !Self.isSnapshotting else { return }
        scanInstalled()
        for app in updates where !isThisApp(app) && !isRunning(app) {
            guard let release = app.release, backoff.allows(app.slug, release: release.id) else { continue }
            enqueue(app, automatically: true)
        }
    }

    func remove(_ app: CatalogApp) async {
        guard let copy = state(of: app).installedApp, jobs[app.slug] == nil else { return }
        jobs[app.slug] = Job(phase: .removing)
        do {
            try await Installer.remove(copy, name: app.name)
        } catch {
            self.error = "\(app.name): \(error.localizedDescription)"
        }
        jobs[app.slug] = nil
        scanInstalled()
    }

    // MARK: Recently updated

    private func record(_ update: UpdateRecord) {
        recentUpdates.removeAll { $0.slug == update.slug }
        recentUpdates.insert(update, at: 0)
        recentUpdates = Array(recentUpdates.prefix(30))
        if let data = try? JSONEncoder().encode(recentUpdates) {
            UserDefaults.standard.set(data, forKey: Keys.recentUpdates)
        }
    }

    private static func loadRecentUpdates() -> [UpdateRecord] {
        guard let data = UserDefaults.standard.data(forKey: Keys.recentUpdates) else { return [] }
        return (try? JSONDecoder().decode([UpdateRecord].self, from: data)) ?? []
    }

    #if DEBUG
    /// Fills the store from saved files for offscreen snapshots, without the network or the sign-in.
    func loadForSnapshots(catalog: Catalog, details: [String: AppDetails], installed: [InstalledApp], jobs: [String: Job],
                          recent: [UpdateRecord], fileInfo: [URL: FileInfo]) {
        apps = catalog.apps
        categories = catalog.categories ?? []
        collections = catalog.collections ?? []
        self.details = details
        self.installed = installed
        self.jobs = jobs
        jobOrder = Array(jobs.keys).sorted()
        recentUpdates = recent
        self.fileInfo = fileInfo
        lastChecked = Date().addingTimeInterval(-120)
        detailsLoadedAt = details.mapValues { _ in Date() }
    }
    #endif
}

/// Notifications for automatic updates. Permission is asked when automatic updates are turned on.
enum Notifier {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
    }

    static func post(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}
