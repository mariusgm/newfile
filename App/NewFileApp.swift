import AppKit
import Sparkle
import SwiftUI

@main
struct NewFileApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private static let sponsorsURL = URL(string: "https://github.com/sponsors/mariusgm")!

    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )

    var body: some Scene {
        WindowGroup("NewFile") {
            ContentView()
                .environment(\.locale, Locale(identifier: L10n.appLanguage.rawValue))
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            // No File → New NewFile Window: it opened a second setup window and
            // read like "create a new file". The Dock icon reopens the window.
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .appInfo) {
                Button(L10n.text("Check for Updates…")) {
                    updaterController.checkForUpdates(nil)
                }
                Divider()
                // Tip link only: opens the GitHub Sponsors page in the browser.
                // Leave it out of any Mac App Store build (App Review 3.1.1).
                Button(L10n.text("Support NewFile…")) {
                    NSWorkspace.shared.open(Self.sponsorsURL)
                }
                Button(L10n.text("Uninstall NewFile…")) {
                    UninstallHelper.run()
                }
            }
            // One Settings window for every entry point (see
            // PreferencesWindowController); no SwiftUI Settings scene.
            CommandGroup(replacing: .appSettings) {
                Button(L10n.text("Settings…")) {
                    PreferencesWindowController.shared.show()
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Removes Show Tab Bar / Show All Tabs from the View menu: the setup
        // and Settings windows have nothing to tab.
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        DistributedNotificationCenter.default().addObserver(
            forName: NewFileNotification.openPreferences,
            object: nil,
            queue: .main
        ) { _ in
            // Clear the latch so a later cold launch doesn't replay this.
            SettingsStore.appGroupStore()?.pendingOpenPreferences = false
            Task { @MainActor in
                PreferencesWindowController.shared.show()
            }
        }

        // Consume the launch latch set by the extension. The distributed
        // notification posted right before NSWorkspace.shared.open lands
        // before this observer registers, so when the app is launched cold
        // the notification is missed — the latch is the durable handoff.
        if let store = SettingsStore.appGroupStore(), store.pendingOpenPreferences {
            store.pendingOpenPreferences = false
            Task { @MainActor in
                PreferencesWindowController.shared.show()
            }
        }

        verifyAppGroup()
    }

    private func verifyAppGroup() {
        if SettingsStore.appGroupStore() == nil {
            let alert = NSAlert()
            alert.messageText = L10n.text("NewFile is misconfigured")
            alert.informativeText = L10n.text("NewFile can't reach its shared settings store. This usually means the app needs to be reinstalled. Settings won't sync between the app and the Finder extension until this is fixed.")
            alert.alertStyle = .warning
            alert.addButton(withTitle: L10n.text("OK"))
            alert.runModal()
        }
    }
}
