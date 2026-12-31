# NewFile — New File button for macOS Finder

By [mariusgm](https://github.com/mariusgm) · [newfile.dev](https://newfile.dev)

**Free, open-source, native.** A small [Finder Sync Extension](https://developer.apple.com/documentation/findersync/fifindersync) that adds the missing "New File" button to macOS Finder — right-click menu and toolbar. No Automator, no shell scripts, no setup beyond enabling the extension once.

- **Any file type** — `.txt` enabled by default, plus 8 built-in presets (`.md`, `.json`, `.sh`, `.env`, `.yml`, `.gitignore`, `.html`, `.rtf`). Add your own (`.tsx`, `.toml`, whatever you need).
- **Starter templates** — pre-fill new files with frontmatter, shebang lines, a JSON skeleton, or any boilerplate you reuse.
- **Drag-to-reorder** — set the menu order in Settings; the right-click and toolbar menus both follow it.
- **Submenu mode** — optionally collapse all types under a single "New File ▸" right-click entry.
- **Auto-incrementing names** — `New Text File.txt`, then `New Text File 2.txt`, and so on. Reveals and selects the new file.
- **Auto-updates** via Sparkle — no need to re-download.

> macOS Finder lets you create a New Folder but not a New File. NewFile fixes that — the way it should have shipped.

<p align="center">
  <img src=".github/assets/demo.gif" alt="NewFile demo — right-click in Finder to create a new text file, turn on Markdown in NewFile Settings, then create a Markdown file">
</p>

## Install

NewFile is not on the Mac App Store. Install it with Homebrew or the DMG below.

### Homebrew (recommended)

```sh
brew install mariusgm/newfile/newfile
```

Then launch NewFile once (`open -a NewFile`). macOS only registers the Finder extension after the app's first launch — until then the toggle below won't appear.

### Manual

1. Download the latest `NewFile.dmg` from [Releases](https://github.com/mariusgm/newfile/releases).
2. Drag `NewFile.app` to `/Applications`.
3. Launch it once. Follow the in-app instructions to enable the Finder extension.

## Enable the Finder extension (one time)

NewFile must have been launched at least once first.

Open System Settings → **General → Login Items & Extensions**, then:

- **macOS 27 "Golden Gate":** under **Extensions**, choose **By Category**, click the ⓘ next to **File Providers**, and turn on **NewFile**. macOS lists NewFile there rather than under Finder.
- **macOS 26 and earlier:** scroll to **Added Extensions** and toggle **NewFile Extension**.

> On macOS Sequoia 15.0 and 15.1 the Extensions UI was buggy — update to 15.2 or later if NewFile Extension doesn't appear in the toggle list.

> If NewFile doesn't appear under File Providers on macOS 27, please
> [open an issue](https://github.com/mariusgm/newfile/issues).

## Interface language

In **NewFile → Settings… → Language**, choose **Follow System** (the default), English, 简体中文, 繁體中文, Español, or Français. Reopen NewFile to apply the selection to its windows; Finder reads the shared preference the next time you open its menu. Unsupported system languages fall back to English if none of your preferred languages is supported.

New presets use translated menu labels. Existing saved labels, filenames, and template contents stay unchanged.

## Add the toolbar button

In any Finder window: **View → Customize Toolbar…** → drag the NewFile icon into the toolbar where you want it.

## Use it

- **Toolbar button**: click → menu pops with "New Text File" → click → file created and selected.
- **Right-click**: anywhere in a Finder window background → "New Text File". Right-clicking a file or folder offers the same items when Finder reports the folder the window shows; the new file lands there, beside what you clicked (never inside a clicked folder). Where it doesn't (for example items inside an expanded folder in list view, results drawn from several folders, as in Search or Recents, and possibly older macOS versions), use the background or the toolbar button.

The created file is named `New Text File.txt`. If that name exists, it becomes `New Text File 2.txt`, then `New Text File 3.txt`, and so on.

### iCloud Drive: use the toolbar button

On recent macOS versions, Finder doesn't show right-click items from third-party Finder extensions inside **iCloud Drive** folders — including Desktop and Documents when they sync to iCloud. Finder Sync extensions were designed around a folder each extension owns, and iCloud Drive manages these folders itself ([Apple Developer Forums](https://developer.apple.com/forums/thread/737283)). Other Finder Sync apps report the same behavior. We haven't identified a supported Finder Sync workaround that restores the right-click menu there. **The toolbar button works in iCloud Drive** — add it once (above) and use it there.

### Shell scripts: macOS blocks `./script.sh`

macOS puts a quarantine flag on every file a sandboxed app or extension creates, and Finder extensions are sandboxed. A flagged script doesn't run directly: `./script.sh` fails with "operation not permitted", even after `chmod +x`. Either run it through its shell (`sh script.sh`), or clear the flag once:

```sh
xattr -d com.apple.quarantine script.sh
chmod +x script.sh
```

## Customize

Open **NewFile.app → ⌘,** (or click the toolbar dropdown → **Customize…**) to manage file types, templates, menu order, and submenu mode. Each type has an editable **menu label** (what Finder shows) and a **default filename**; leave the filename empty for dotfile-style names (`.env`, `.gitignore`). A **Rich Text (.rtf)** type ships with a minimal RTF header so the file opens in TextEdit; an empty `.rtf` isn't a valid RTF document. The **Add…/Edit…** button per row manages that type's starter template.

## Build from source

```sh
git clone https://github.com/mariusgm/newfile.git
cd newfile
brew install xcodegen
xcodegen generate
open NewFile.xcodeproj
```

In Xcode: select the **NewFile** scheme, ⌘R to build & run. See [`setup.md`](setup.md) for code signing and notarization notes if you want to distribute your own build.

### Project layout

```
newfile/
├── App/                 SwiftUI host app — setup window, Settings (file types + templates), uninstall
├── Extension/           FIFinderSync subclass — toolbar + context menu + file creation
├── Shared/              file-type model, presets and settings store used by both targets
├── Tests/               unit tests
├── project.yml          xcodegen project definition (regenerable)
├── README.md
└── setup.md             codesigning + notarization + release notes
```

The host app (`NewFile.app`) embeds the Finder Sync extension and holds the setup window and Settings, where you add, edit and reorder file types. Files are created by the extension, in `Extension/FinderSync.swift`.

## Uninstall

Quitting NewFile doesn't stop the Finder extension — Finder keeps it running as its own process, which is why macOS can say the app is "in use" when you try to delete it.

**Homebrew:** `brew uninstall --cask newfile` (add `--zap` to also remove your saved file types).

**Manual (DMG install):**
1. Quit NewFile (⌘Q).
2. Turn off NewFile in System Settings → General → Login Items & Extensions. The toggle's location depends on your macOS version: see [Enable the Finder extension](#enable-the-finder-extension-one-time).
3. Drag NewFile.app from Applications to the Trash.
4. Optional — remove saved settings: delete `~/Library/Group Containers/Q7VD7MTRL8.dev.newfile.NewFile`.

## How it works

NewFile is implemented as a [Finder Sync Extension](https://developer.apple.com/documentation/findersync/fifindersync) (`FIFinderSync`) — Apple's supported way to add toolbar buttons and context menus to Finder. It runs sandboxed under macOS's app extension model. No private APIs, no SIMBL, no Finder injection.

When you click the toolbar button or context menu item:
1. The extension reads the targeted folder via `FIFinderSyncController.targetedURL()`.
2. It picks a unique filename (`New Text File.txt`, then `New Text File 2.txt`, etc.).
3. It writes the new file with that type's template, or leaves it empty if there is none.
4. It calls `NSWorkspace.selectFile` to reveal and select the file.

## License

[MIT](LICENSE) — do whatever, no warranty.

## Support

NewFile is free and stays free. If it saves you time, you can [sponsor its development](https://github.com/sponsors/mariusgm).

## Related

- [MacNewFile](https://github.com/GarfieldFluffJr/MacNewFile) — older Objective-C implementation of the same idea
- [New File Menu](https://apps.apple.com/us/app/new-file-menu/id1064959555) — paid MAS alternative ($2.99)
- [iBoysoft MagicMenu](https://iboysoft.com/magic-menu/) — paid right-click utility ($19.99/yr) that bundles new-file
