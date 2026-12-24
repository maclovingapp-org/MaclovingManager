import MaclovingKit
import MaclovingOnboarding
import SwiftUI

@main
struct MaclovingManagerApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @StateObject private var macloving: Macloving
    @StateObject private var store: Store
    @StateObject private var navigator = Navigator()
    @AppStorage(Store.Keys.showMenuBarExtra) private var showMenuBar = false

    init() {
        Typography.register()
        // Every Macloving app is free, with no accounts (since 2026-12-19), so there is nothing to sign in to.
        let macloving = Macloving(appSlug: "macloving-manager", baseURL: Store.baseURL)
        _macloving = StateObject(wrappedValue: macloving)
        let updates = macloving.updates
        let store = Store(baseURL: Store.baseURL, updateSelf: { updates.checkForUpdates() })
        _store = StateObject(wrappedValue: store)
        AppDelegate.store = store
    }

    var body: some Scene {
        Window("Macloving", id: "main") {
            ContentView()
                .environmentObject(store)
                .environmentObject(navigator)
                .frame(minWidth: 900, minHeight: 600)
                .onAppear {
                    store.navigator = navigator
                    #if DEBUG
                    // Offscreen screenshots of every page for review: -writeSnapshots <folder>
                    if let i = CommandLine.arguments.firstIndex(of: "-writeSnapshots"), i + 1 < CommandLine.arguments.count {
                        Snapshots.write(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]), store: store, navigator: navigator)
                        return
                    }
                    // Screenshots in dark mode without changing the system: -appearance dark
                    if let i = CommandLine.arguments.firstIndex(of: "-appearance"), i + 1 < CommandLine.arguments.count {
                        NSApp.appearance = NSAppearance(named: CommandLine.arguments[i + 1] == "dark" ? .darkAqua : .aqua)
                    }
                    // Offscreen screenshots of the welcome pages and the About window: -writeOnboardingSnapshots <folder>
                    if let i = CommandLine.arguments.firstIndex(of: "-writeOnboardingSnapshots"), i + 1 < CommandLine.arguments.count {
                        Snapshots.writeWelcome(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
                        return
                    }
                    #endif
                    MaclovingOnboarding.showIfNeeded(style: MaclovingWelcome.style) { MaclovingWelcome.pages() }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1160, height: 760)
        .commands {
            // No help book: drop the system's "Macloving Help" item, which only says help isn't available.
            CommandGroup(replacing: .help) {}
            // The sidebar is always visible: no Show/Hide Sidebar item.
            CommandGroup(replacing: .sidebar) {}
            NavigationCommands(store: store, navigator: navigator)
            // The search field lives in the window's own top bar, so Find points at it.
            CommandGroup(after: .textEditing) {
                Button("Find") { navigator.openSearch() }
                    .keyboardShortcut("f")
                Button("Search Apps") { navigator.openSearch() }
                    .keyboardShortcut("k")
            }
            CommandGroup(after: .toolbar) {
                Toggle("Show in Menu Bar", isOn: $showMenuBar)
            }
            MaclovingCommands(macloving: macloving)
            MaclovingOnboardingCommand(style: MaclovingWelcome.style) { MaclovingWelcome.pages() }
        }

        MenuBarExtra(isInserted: $showMenuBar) {
            MenuBarPanel()
                .environmentObject(store)
                .environmentObject(navigator)
                .onAppear { store.navigator = navigator }
        } label: {
            MenuBarLabel().environmentObject(store)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static weak var store: Store?

    /// Quitting (or closing the last window) while an app is being swapped waits the few seconds until it's in place.
    /// Downloads don't hold it up.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard Self.store?.isReplacingApps == true else { return .terminateNow }
        Task { @MainActor in
            for _ in 0..<600 where Self.store?.isReplacingApps == true { try? await Task.sleep(for: .milliseconds(100)) }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// With the menu bar item on, Macloving keeps running (and checking for updates) after its window closes.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !UserDefaults.standard.bool(forKey: Store.Keys.showMenuBarExtra)
    }
}
