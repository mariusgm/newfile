import Cocoa
import FinderSync
import os

private let log = Logger(subsystem: "dev.newfile.NewFile", category: "extension")

final class FinderSync: FIFinderSync {

    private let settings: SettingsStore? = SettingsStore.appGroupStore()

    // Snapshot of entries indexed by NSMenuItem.tag at menu-construction time.
    // representedObject can't carry a Swift struct across the FinderSync XPC bridge,
    // so the action handler looks the entry up by tag instead.
    private var menuEntrySnapshot: [FileTypeEntry] = []

    // Landing folder fixed when an items menu (#31) is built: the action callback can't tell which
    // menu kind it came from, and by then Finder's selection may have moved on. nil for every other
    // menu, which keep resolving the folder at click time as before.
    private var menuTargetDirectory: URL?

    override init() {
        super.init()
        FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/")]
        log.info("FinderSync init")
    }

    // MARK: - Toolbar item

    override var toolbarItemName: String { "NewFile" }

    override var toolbarItemToolTip: String { "Create a new file in this folder" }

    override var toolbarItemImage: NSImage {
        Self.toolbarIcon(accessibility: "New File")
    }

    // MARK: - Menus

    override func menu(for menu: FIMenuKind) -> NSMenu? {
        switch menu {
        case .contextualMenuForItems:
            return buildItemsMenu()
        case .toolbarItemMenu:
            return buildToolbarMenu()
        default:
            // Window background and sidebar: unchanged.
            return buildContextMenu()
        }
    }

    /// Right-click on files or folders (#31): the same rows as the window background, creating beside
    /// the clicked items. No rows when the folder is ambiguous (`ItemMenuTarget`).
    private func buildItemsMenu() -> NSMenu? {
        let controller = FIFinderSyncController.default()
        guard let directory = ItemMenuTarget.directory(
            target: controller.targetedURL(),
            selected: controller.selectedItemURLs() ?? []
        ) else {
            menuTargetDirectory = nil
            log.info("items menu: no unambiguous folder, no rows")
            return nil
        }
        let menu = buildContextMenu()
        menuTargetDirectory = directory
        return menu
    }

    private func buildToolbarMenu() -> NSMenu {
        let menu = NSMenu(title: "")
        menuEntrySnapshot = []
        menuTargetDirectory = nil
        let entries = settings?.enabledTypes ?? []
        if entries.isEmpty {
            appendEmptyRow(to: menu)
        } else if settings?.useRightClickSubmenu == true {
            populateCategorizedMenu(menu, entries: entries, categories: settings?.categories ?? [])
        } else {
            for entry in entries { addRow(for: entry, to: menu) }
        }
        menu.addItem(NSMenuItem.separator())
        appendCustomizeRow(to: menu)
        return menu
    }

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu(title: "")
        menuEntrySnapshot = []
        menuTargetDirectory = nil
        let entries = settings?.enabledTypes ?? []
        if entries.isEmpty {
            appendEmptyRow(to: menu)
            return menu
        }
        if settings?.useRightClickSubmenu == true {
            let parent = NSMenuItem(title: "New File", action: nil, keyEquivalent: "")
            parent.image = Self.menuIcon()
            let sub = NSMenu(title: "")
            populateCategorizedMenu(sub, entries: entries, categories: settings?.categories ?? [])
            parent.submenu = sub
            menu.addItem(parent)
        } else {
            for entry in entries { addRow(for: entry, to: menu) }
        }
        return menu
    }

    /// Populates a submenu with top-level entries followed by user-defined category
    /// submenus. Categories with no enabled entries or blank names are skipped.
    private func populateCategorizedMenu(
        _ menu: NSMenu,
        entries: [FileTypeEntry],
        categories: [FileTypeCategory]
    ) {
        let grouping = FileTypeMenuGrouping.build(entries: entries, categories: categories)
        for entry in grouping.topLevel {
            addRow(for: entry, to: menu)
        }
        if !grouping.topLevel.isEmpty && !grouping.sections.isEmpty {
            menu.addItem(NSMenuItem.separator())
        }
        for section in grouping.sections {
            let catItem = NSMenuItem(title: section.title, action: nil, keyEquivalent: "")
            catItem.image = Self.categoryIcon(accessibility: section.title)
            let catSubmenu = NSMenu(title: section.title)
            for entry in section.entries {
                addRow(for: entry, to: catSubmenu)
            }
            catItem.submenu = catSubmenu
            menu.addItem(catItem)
        }
    }

    private func appendCustomizeRow(to menu: NSMenu) {
        let item = NSMenuItem(
            title: "Customize…",
            action: #selector(openPreferences(_:)),
            keyEquivalent: ""
        )
        item.target = self
        menu.addItem(item)
    }

    private func appendEmptyRow(to menu: NSMenu) {
        let item = NSMenuItem(
            title: "Enable a file type in NewFile…",
            action: #selector(openPreferences(_:)),
            keyEquivalent: ""
        )
        item.target = self
        menu.addItem(item)
    }

    @objc func openPreferences(_ sender: AnyObject?) {
        log.info("openPreferences requested")
        // Latch the launch-intent BEFORE posting the notification + opening
        // the host. If the app is already running, the observer fires and
        // clears the latch immediately. If the app needs to launch, the
        // notification beats the observer's registration; the AppDelegate
        // checks-and-clears the latch on launch as a fallback.
        settings?.pendingOpenPreferences = true
        DistributedNotificationCenter.default().postNotificationName(
            NewFileNotification.openPreferences,
            object: nil, userInfo: nil, deliverImmediately: true
        )
        if let url = hostAppURL() {
            NSWorkspace.shared.open(url)
        }
    }

    private func hostAppURL() -> URL? {
        // Extension bundle is .../NewFile.app/Contents/PlugIns/NewFileExtension.appex.
        // Walk up four levels to land on the host app.
        let bundle = Bundle(for: FinderSync.self).bundleURL
        return bundle
            .deletingLastPathComponent()  // PlugIns
            .deletingLastPathComponent()  // Contents
            .deletingLastPathComponent()  // NewFile.app
    }

    private func addRow(for entry: FileTypeEntry, to menu: NSMenu) {
        let item = NSMenuItem(
            title: entry.menuTitle,
            action: #selector(createFromMenuItem(_:)),
            keyEquivalent: ""
        )
        item.target = self
        item.image = Self.menuIcon()
        item.tag = menuEntrySnapshot.count
        menuEntrySnapshot.append(entry)
        menu.addItem(item)
    }

    private static func toolbarIcon(accessibility: String?) -> NSImage {
        let image = NSImage(systemSymbolName: "square.and.pencil",
                            accessibilityDescription: accessibility)
            ?? NSImage()
        image.isTemplate = true
        return image
    }

    private static func menuIcon() -> NSImage {
        guard let base = NSImage(systemSymbolName: "square.and.pencil",
                                 accessibilityDescription: "New File") else {
            return NSImage()
        }
        let config = NSImage.SymbolConfiguration(paletteColors: [.labelColor])
        return base.withSymbolConfiguration(config) ?? base
    }

    private static func categoryIcon(accessibility: String?) -> NSImage {
        guard let base = NSImage(systemSymbolName: "folder",
                                 accessibilityDescription: accessibility) else {
            return NSImage()
        }
        let config = NSImage.SymbolConfiguration(paletteColors: [.labelColor])
        return base.withSymbolConfiguration(config) ?? base
    }

    // MARK: - Actions

    @objc func createFromMenuItem(_ sender: AnyObject?) {
        guard let item = sender as? NSMenuItem,
              menuEntrySnapshot.indices.contains(item.tag) else {
            log.error("createFromMenuItem: tag \(((sender as? NSMenuItem)?.tag ?? -1)) out of range (snapshot=\(self.menuEntrySnapshot.count))")
            NSSound.beep()
            return
        }
        performCreate(entry: menuEntrySnapshot[item.tag])
    }

    private func performCreate(entry: FileTypeEntry) {
        log.info("create entry=\(entry.menuTitle, privacy: .public) ext=\(entry.ext, privacy: .public)")

        let directory: URL?
        if let fixed = menuTargetDirectory {
            directory = fixed
        } else {
            let controller = FIFinderSyncController.default()
            directory = directoryForCreation(target: controller.targetedURL(),
                                             selected: controller.selectedItemURLs())
        }

        guard let directory else {
            log.error("No target directory available")
            NSSound.beep()
            return
        }

        do {
            let url = try createFile(for: entry, in: directory)
            log.info("created file=\(url.path, privacy: .private)")
            // Posted only after a successful write: the setup window's step 2
            // checkmark reads this as "NewFile has created a file".
            DistributedNotificationCenter.default().postNotificationName(
                NewFileNotification.toolbarOrMenuUsed,
                object: nil, userInfo: nil, deliverImmediately: true
            )
            revealFile(at: url)
        } catch {
            // The description can name the file and its folder, so only the error code is public.
            let nsError = error as NSError
            log.error("create failed: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public) \(nsError.localizedDescription, privacy: .private)")
            NSSound.beep()
        }
    }

    // MARK: - Helpers

    private func createFile(for entry: FileTypeEntry, in directory: URL) throws -> URL {
        let url = FilenameGenerator.uniqueFileURL(
            in: directory, baseName: entry.baseName, ext: entry.ext
        )
        let scoped = directory.startAccessingSecurityScopedResource()
        defer { if scoped { directory.stopAccessingSecurityScopedResource() } }
        let data = entry.template.data(using: .utf8) ?? Data()
        try data.write(to: url, options: [.withoutOverwriting])
        return url
    }

    private func directoryForCreation(target: URL?, selected: [URL]?) -> URL? {
        if let target { return resolvedDirectory(for: target) }
        if let first = selected?.first { return resolvedDirectory(for: first) }
        return nil
    }

    private func resolvedDirectory(for url: URL) -> URL {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir),
           isDir.boolValue {
            return url
        }
        return url.deletingLastPathComponent()
    }

    private func revealFile(at url: URL) {
        NSWorkspace.shared.selectFile(
            url.path,
            inFileViewerRootedAtPath: url.deletingLastPathComponent().path
        )
    }
}
