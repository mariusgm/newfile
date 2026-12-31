import AppKit

/// "Uninstall NewFile…" flow for DMG users. Quitting the app never stops the
/// Finder extension (Finder/pkd owns that process), so dragging the app to
/// the Trash reports "in use". This disables the appex first, then hands the
/// actual deletion to the user — nothing is removed without a drag to Trash.
@MainActor
enum UninstallHelper {
    static func run() {
        let confirm = NSAlert()
        confirm.messageText = L10n.text("Uninstall NewFile?")
        confirm.informativeText = L10n.text("This turns off the Finder extension and reveals NewFile in Finder so you can drag it to the Trash. Nothing is deleted automatically.")
        confirm.alertStyle = .warning
        confirm.addButton(withTitle: L10n.text("Continue"))
        confirm.addButton(withTitle: L10n.text("Cancel"))
        let removeSettings = NSButton(
            checkboxWithTitle: L10n.text("Also remove my saved file types"),
            target: nil, action: nil
        )
        removeSettings.state = .off
        confirm.accessoryView = removeSettings
        guard confirm.runModal() == .alertFirstButtonReturn else { return }

        // Stop Finder from loading the appex, then end the running instance.
        // The pkill pattern matches the appex path only, never the host app.
        runTool("/usr/bin/pluginkit",
                ["-e", "ignore", "-i", "dev.newfile.NewFile.NewFileExtension"])
        runTool("/usr/bin/pkill", ["-f", "NewFileExtension.appex"])

        if removeSettings.state == .on {
            let group = FileManager.default
                .homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Group Containers/\(SettingsStore.appGroupID)")
            try? FileManager.default.removeItem(at: group)
        }

        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])

        let done = NSAlert()
        done.messageText = L10n.text("Finder extension disabled")
        done.informativeText = L10n.text("To finish, drag NewFile to the Trash. NewFile will now quit.")
        done.addButton(withTitle: L10n.text("Quit NewFile"))
        done.runModal()
        NSApp.terminate(nil)
    }

    private static func runTool(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
        p.waitUntilExit()
    }
}
