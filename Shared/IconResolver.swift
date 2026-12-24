import AppKit
import Foundation
import UniformTypeIdentifiers

/// Describes what an icon is being inferred or picked for.
///
/// Both file types and categories (submenus/groups) flow through the same
/// resolution, inference, fallback, and picker pipeline via this enum.
enum IconSubject: Equatable, Hashable {
    case fileType(ext: String)
    case category(name: String)
}

/// Adopted by models that display a customizable SF Symbol icon in Finder
/// menus and Settings (currently `FileTypeEntry`, and future category models).
protocol IconRepresentable {
    /// User-chosen SF Symbol name, or `nil` to infer automatically.
    var iconName: String? { get set }
    /// Inference and fallback context for this item.
    var iconSubject: IconSubject { get }
}

extension IconRepresentable {
    /// Normalized custom symbol name (`nil` when unset or blank).
    var customIconName: String? {
        IconResolver.normalizedCustomSymbol(iconName)
    }

    /// True when the user has explicitly selected a custom icon.
    var hasCustomIcon: Bool {
        customIconName != nil
    }

    /// The predefined fallback symbol for this item's subject.
    var defaultIconName: String {
        IconResolver.defaultSymbol(for: iconSubject)
    }

    /// The SF Symbol name inferred automatically from this item's subject.
    var inferredIconName: String {
        IconResolver.inferredSymbol(for: iconSubject)
    }

    /// The effective SF Symbol name to display (valid custom override, else
    /// inferred symbol, else predefined fallback).
    var resolvedIconName: String {
        IconResolver.resolveSymbol(custom: iconName, for: iconSubject)
    }
}

/// Resolves, infers, validates, and renders SF Symbol icons for any `IconSubject`.
enum IconResolver {
    static let defaultFileTypeSymbol = "doc"
    static let defaultCategorySymbol = "folder"

    /// Predefined fallback symbol used when automatic inference cannot match.
    static func defaultSymbol(for subject: IconSubject) -> String {
        switch subject {
        case .fileType:
            return defaultFileTypeSymbol
        case .category:
            return defaultCategorySymbol
        }
    }

    /// Trims whitespace from a stored custom icon name; blank strings normalize to `nil`.
    static func normalizedCustomSymbol(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// Returns true if the current macOS version provides an SF Symbol with this name.
    static func isSymbolAvailable(_ symbolName: String) -> Bool {
        guard let normalized = normalizedCustomSymbol(symbolName) else { return false }
        return NSImage(systemSymbolName: normalized, accessibilityDescription: nil) != nil
    }

    /// Resolves the final SF Symbol name for a subject:
    /// 1. Valid custom symbol override if present and available
    /// 2. Automatically inferred symbol if available
    /// 3. Subject's predefined default symbol
    static func resolveSymbol(
        custom: String?,
        for subject: IconSubject,
        isAvailable: (String) -> Bool = IconResolver.isSymbolAvailable
    ) -> String {
        if let customName = normalizedCustomSymbol(custom), isAvailable(customName) {
            return customName
        }
        let inferred = inferredSymbol(for: subject)
        if isAvailable(inferred) {
            return inferred
        }
        return defaultSymbol(for: subject)
    }

    /// Infers the best SF Symbol name for a file type extension or category name,
    /// falling back to `defaultSymbol(for:)` when nothing matches.
    static func inferredSymbol(for subject: IconSubject) -> String {
        switch subject {
        case .fileType(let ext):
            return inferFileTypeSymbol(for: ext)
        case .category(let name):
            return inferCategorySymbol(for: name)
        }
    }

    /// Renders an SF Symbol configured for Finder `NSMenuItem.image`.
    static func menuImage(
        for item: some IconRepresentable,
        accessibilityDescription: String? = nil
    ) -> NSImage {
        let symbolName = resolveSymbol(custom: item.iconName, for: item.iconSubject)
        return menuImage(
            symbolName: symbolName,
            fallback: defaultSymbol(for: item.iconSubject),
            accessibilityDescription: accessibilityDescription
        )
    }

    /// Canvas size (in points) for Finder menu icons.
    /// FinderSync stretches non-square `NSMenuItem.image` values into a square
    /// slot, so every symbol is rendered aspect-fit inside a 16×16 square.
    static let menuIconSize: CGFloat = 16

    /// Renders an SF Symbol aspect-fit inside a square 16×16pt (@2x Retina)
    /// image for Finder `NSMenuItem.image`, tinted with `.labelColor` for the
    /// active appearance (white in Dark Mode, dark in Light Mode) because
    /// FinderSync XPC drops `isTemplate` tinting and draws literal bitmap RGB.
    static func menuImage(
        symbolName: String,
        fallback: String = defaultFileTypeSymbol,
        accessibilityDescription: String? = nil,
        appearance: NSAppearance? = nil
    ) -> NSImage {
        let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: accessibilityDescription)
            ?? NSImage(systemSymbolName: fallback, accessibilityDescription: accessibilityDescription)
            ?? NSImage()

        let effectiveAppearance = appearance ?? NSApp?.effectiveAppearance ?? NSAppearance.currentDrawing()

        let canvasSide = menuIconSize
        let maxGlyphSide: CGFloat = 15
        let scaleFactor = 2
        let pixelSide = Int(canvasSide) * scaleFactor

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelSide,
            pixelsHigh: pixelSide,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            let fallbackConfig = NSImage.SymbolConfiguration(paletteColors: [.labelColor])
            return base.withSymbolConfiguration(fallbackConfig) ?? base
        }
        rep.size = NSSize(width: canvasSide, height: canvasSide)

        effectiveAppearance.performAsCurrentDrawingAppearance {
            let tint = NSColor.labelColor.usingColorSpace(.deviceRGB) ?? .labelColor
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold, scale: .medium)
                .applying(NSImage.SymbolConfiguration(paletteColors: [tint]))
            let configured = base.withSymbolConfiguration(symbolConfig) ?? base

            let sourceSize = configured.size
            let scale: CGFloat
            if sourceSize.width > 0 && sourceSize.height > 0 {
                scale = min(maxGlyphSide / sourceSize.width, maxGlyphSide / sourceSize.height)
            } else {
                scale = 1
            }

            let drawSize = NSSize(width: sourceSize.width * scale, height: sourceSize.height * scale)
            let drawRect = NSRect(
                x: (canvasSide - drawSize.width) / 2,
                y: (canvasSide - drawSize.height) / 2,
                width: drawSize.width,
                height: drawSize.height
            )

            NSGraphicsContext.saveGraphicsState()
            if let context = NSGraphicsContext(bitmapImageRep: rep) {
                NSGraphicsContext.current = context
                context.imageInterpolation = .high
                configured.draw(
                    in: drawRect,
                    from: .zero,
                    operation: .sourceOver,
                    fraction: 1.0
                )
            }
            NSGraphicsContext.restoreGraphicsState()
        }

        let image = NSImage(size: NSSize(width: canvasSide, height: canvasSide))
        image.addRepresentation(rep)
        image.accessibilityDescription = accessibilityDescription
        return image
    }

    // MARK: - File type inference

    private static func inferFileTypeSymbol(for rawExt: String) -> String {
        var ext = rawExt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while ext.hasPrefix(".") { ext.removeFirst() }
        guard !ext.isEmpty else { return defaultFileTypeSymbol }

        // 1. Exact curated match (including compound extensions like "d.ts", "tar.gz").
        if let direct = extensionSymbolMap[ext] {
            return direct
        }

        // 2. Last component of a compound extension (e.g. "spec.ts" -> "ts", "env.local" -> check prefix too).
        if ext.contains(".") {
            let parts = ext.split(separator: ".").map(String.init)
            if let last = parts.last, let matched = extensionSymbolMap[last] {
                return matched
            }
            if let first = parts.first, let matched = extensionSymbolMap[first] {
                return matched
            }
        }

        // 3. System UTType fallback for any macOS-registered file extension.
        let utExt = ext.split(separator: ".").last.map(String.init) ?? ext
        if let utType = UTType(filenameExtension: utExt),
           let mapped = symbolForUTType(utType) {
            return mapped
        }

        return defaultFileTypeSymbol
    }

    private static func symbolForUTType(_ type: UTType) -> String? {
        // Check programming script types before `.shellScript`, because Apple's
        // UTType hierarchy makes python/ruby/perl/php conform to `.shellScript`.
        if type.conforms(to: .pythonScript)
            || type.conforms(to: .rubyScript)
            || type.conforms(to: .perlScript)
            || type.conforms(to: .phpScript)
            || type.conforms(to: .javaScript)
            || type.conforms(to: .appleScript) {
            return "chevron.left.forwardslash.chevron.right"
        }
        if type.conforms(to: .shellScript) || type.conforms(to: .unixExecutable) {
            return "terminal"
        }
        if type.conforms(to: .json) {
            return "curlybraces"
        }
        if type.conforms(to: .yaml) || type.conforms(to: .propertyList) {
            return "gearshape"
        }
        if type.conforms(to: .html) {
            return "globe"
        }
        if type.conforms(to: .commaSeparatedText)
            || type.conforms(to: .tabSeparatedText)
            || type.conforms(to: .spreadsheet) {
            return "tablecells"
        }
        if type.conforms(to: .presentation) {
            return "play.rectangle"
        }
        if type.conforms(to: .rtf) || type.conforms(to: .rtfd) || type.conforms(to: .pdf) {
            return "doc.richtext"
        }
        if type.conforms(to: .sourceCode) || type.conforms(to: .script) {
            return "chevron.left.forwardslash.chevron.right"
        }
        if type.conforms(to: .database) {
            return "cylinder.split.1x2"
        }
        if type.conforms(to: .image) {
            return "photo"
        }
        if type.conforms(to: .audio) {
            return "music.note"
        }
        if type.conforms(to: .movie) || type.conforms(to: .video) || type.conforms(to: .audiovisualContent) {
            return "film"
        }
        if type.conforms(to: .archive) {
            return "doc.zipper"
        }
        if type.conforms(to: .font) {
            return "textformat"
        }
        if type.conforms(to: .calendarEvent) {
            return "calendar"
        }
        if type.conforms(to: .vCard) {
            return "person.crop.rectangle"
        }
        if type.conforms(to: .emailMessage) {
            return "envelope"
        }
        if type.conforms(to: .threeDContent) {
            return "cube"
        }
        if type.conforms(to: .plainText) || type.conforms(to: .text) {
            return "doc.text"
        }
        return nil
    }

    // MARK: - Category inference

    private static func inferCategorySymbol(for rawName: String) -> String {
        let normalized = rawName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return defaultCategorySymbol }

        if let direct = categoryKeywordMap[normalized] {
            return direct
        }

        // Tokenize on non-alphanumeric separators so multi-word category names
        // like "Shell Scripts" or "Web Dev" match cleanly.
        let tokens = normalized.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        for token in tokens {
            if let matched = categoryKeywordMap[token] {
                return matched
            }
        }

        return defaultCategorySymbol
    }

    // MARK: - Curated inference tables

    /// Lowercased file extension -> SF Symbol name (all macOS 13+ compatible).
    static let extensionSymbolMap: [String: String] = [
        // Plain text & logs
        "txt": "doc.text",
        "text": "doc.text",
        "log": "doc.text",
        "readme": "doc.text",
        "license": "doc.text",

        // Notes & lightweight markup
        "md": "note.text",
        "markdown": "note.text",
        "mdx": "note.text",
        "rst": "note.text",
        "org": "note.text",
        "adoc": "note.text",
        "tex": "note.text",

        // Rich documents & PDFs
        "rtf": "doc.richtext",
        "rtfd": "doc.richtext",
        "doc": "doc.richtext",
        "docx": "doc.richtext",
        "odt": "doc.richtext",
        "pages": "doc.richtext",
        "pdf": "doc.richtext",

        // JSON & structured data
        "json": "curlybraces",
        "jsonc": "curlybraces",
        "json5": "curlybraces",
        "jsonl": "curlybraces",
        "geojson": "curlybraces",

        // Spreadsheets & tabular data
        "csv": "tablecells",
        "tsv": "tablecells",
        "xls": "tablecells",
        "xlsx": "tablecells",
        "ods": "tablecells",
        "numbers": "tablecells",

        // Databases & query languages
        "sql": "cylinder.split.1x2",
        "sqlite": "cylinder.split.1x2",
        "sqlite3": "cylinder.split.1x2",
        "db": "cylinder.split.1x2",
        "graphql": "cylinder.split.1x2",
        "gql": "cylinder.split.1x2",
        "prisma": "cylinder.split.1x2",

        // Config & settings
        "yml": "gearshape",
        "yaml": "gearshape",
        "toml": "gearshape",
        "ini": "gearshape",
        "cfg": "gearshape",
        "conf": "gearshape",
        "config": "gearshape",
        "properties": "gearshape",
        "plist": "gearshape",
        "editorconfig": "gearshape",
        "npmrc": "gearshape",
        "nvmrc": "gearshape",
        "prettierrc": "gearshape",
        "eslintrc": "gearshape",
        "babelrc": "gearshape",
        "dockerfile": "gearshape",

        // Secrets, env & certificates
        "env": "key",
        "pem": "key",
        "crt": "key",
        "cer": "key",
        "p12": "key",
        "pub": "key",
        "gpg": "key",
        "lock": "lock.doc",

        // Git & ignore files
        "gitignore": "arrow.triangle.branch",
        "gitattributes": "arrow.triangle.branch",
        "gitmodules": "arrow.triangle.branch",
        "gitconfig": "arrow.triangle.branch",
        "gitkeep": "arrow.triangle.branch",
        "dockerignore": "eye.slash",
        "npmignore": "eye.slash",
        "eslintignore": "eye.slash",

        // Shell & scripts
        "sh": "terminal",
        "bash": "terminal",
        "zsh": "terminal",
        "fish": "terminal",
        "csh": "terminal",
        "ksh": "terminal",
        "bat": "terminal",
        "cmd": "terminal",
        "ps1": "terminal",
        "command": "terminal",
        "awk": "terminal",
        "sed": "terminal",

        // Web & styles
        "html": "globe",
        "htm": "globe",
        "xhtml": "globe",
        "astro": "globe",
        "vue": "globe",
        "svelte": "globe",
        "css": "paintbrush",
        "scss": "paintbrush",
        "sass": "paintbrush",
        "less": "paintbrush",
        "styl": "paintbrush",

        // Programming languages
        "swift": "swift",
        "py": "chevron.left.forwardslash.chevron.right",
        "js": "chevron.left.forwardslash.chevron.right",
        "mjs": "chevron.left.forwardslash.chevron.right",
        "cjs": "chevron.left.forwardslash.chevron.right",
        "ts": "chevron.left.forwardslash.chevron.right",
        "mts": "chevron.left.forwardslash.chevron.right",
        "cts": "chevron.left.forwardslash.chevron.right",
        "jsx": "chevron.left.forwardslash.chevron.right",
        "tsx": "chevron.left.forwardslash.chevron.right",
        "d.ts": "chevron.left.forwardslash.chevron.right",
        "rb": "chevron.left.forwardslash.chevron.right",
        "go": "chevron.left.forwardslash.chevron.right",
        "rs": "chevron.left.forwardslash.chevron.right",
        "c": "chevron.left.forwardslash.chevron.right",
        "h": "chevron.left.forwardslash.chevron.right",
        "cpp": "chevron.left.forwardslash.chevron.right",
        "cc": "chevron.left.forwardslash.chevron.right",
        "cxx": "chevron.left.forwardslash.chevron.right",
        "hpp": "chevron.left.forwardslash.chevron.right",
        "m": "chevron.left.forwardslash.chevron.right",
        "mm": "chevron.left.forwardslash.chevron.right",
        "java": "chevron.left.forwardslash.chevron.right",
        "kt": "chevron.left.forwardslash.chevron.right",
        "kts": "chevron.left.forwardslash.chevron.right",
        "scala": "chevron.left.forwardslash.chevron.right",
        "cs": "chevron.left.forwardslash.chevron.right",
        "fs": "chevron.left.forwardslash.chevron.right",
        "php": "chevron.left.forwardslash.chevron.right",
        "pl": "chevron.left.forwardslash.chevron.right",
        "lua": "chevron.left.forwardslash.chevron.right",
        "r": "chevron.left.forwardslash.chevron.right",
        "rmd": "chevron.left.forwardslash.chevron.right",
        "rproj": "chevron.left.forwardslash.chevron.right",
        "dart": "chevron.left.forwardslash.chevron.right",
        "ex": "chevron.left.forwardslash.chevron.right",
        "exs": "chevron.left.forwardslash.chevron.right",
        "erl": "chevron.left.forwardslash.chevron.right",
        "hs": "chevron.left.forwardslash.chevron.right",
        "clj": "chevron.left.forwardslash.chevron.right",
        "zig": "chevron.left.forwardslash.chevron.right",
        "nim": "chevron.left.forwardslash.chevron.right",
        "jl": "chevron.left.forwardslash.chevron.right",
        "sol": "chevron.left.forwardslash.chevron.right",
        "proto": "chevron.left.forwardslash.chevron.right",
        "xml": "chevron.left.forwardslash.chevron.right",
        "xaml": "chevron.left.forwardslash.chevron.right",
        "makefile": "chevron.left.forwardslash.chevron.right",
        "cmake": "chevron.left.forwardslash.chevron.right",
        "gradle": "chevron.left.forwardslash.chevron.right",

        // Presentations
        "ppt": "play.rectangle",
        "pptx": "play.rectangle",
        "key": "play.rectangle",
        "keynote": "play.rectangle",
        "odp": "play.rectangle",

        // Images & design
        "png": "photo",
        "jpg": "photo",
        "jpeg": "photo",
        "gif": "photo",
        "webp": "photo",
        "heic": "photo",
        "heif": "photo",
        "tiff": "photo",
        "tif": "photo",
        "bmp": "photo",
        "ico": "photo",
        "icns": "photo",
        "svg": "photo",
        "psd": "photo",
        "ai": "photo",
        "sketch": "photo",
        "fig": "photo",

        // Audio
        "mp3": "music.note",
        "wav": "music.note",
        "aac": "music.note",
        "flac": "music.note",
        "m4a": "music.note",
        "ogg": "music.note",
        "opus": "music.note",
        "aiff": "music.note",
        "midi": "music.note",
        "mid": "music.note",

        // Video
        "mp4": "film",
        "mov": "film",
        "mkv": "film",
        "avi": "film",
        "webm": "film",
        "m4v": "film",
        "wmv": "film",
        "flv": "film",

        // Archives
        "zip": "doc.zipper",
        "tar": "doc.zipper",
        "gz": "doc.zipper",
        "tgz": "doc.zipper",
        "tar.gz": "doc.zipper",
        "bz2": "doc.zipper",
        "xz": "doc.zipper",
        "7z": "doc.zipper",
        "rar": "doc.zipper",
        "dmg": "doc.zipper",
        "pkg": "doc.zipper",
        "iso": "doc.zipper",

        // Fonts, calendar, contacts, email, 3D, books
        "ttf": "textformat",
        "otf": "textformat",
        "woff": "textformat",
        "woff2": "textformat",
        "ics": "calendar",
        "vcf": "person.crop.rectangle",
        "eml": "envelope",
        "msg": "envelope",
        "obj": "cube",
        "stl": "cube",
        "fbx": "cube",
        "usdz": "cube",
        "gltf": "cube",
        "glb": "cube",
        "blend": "cube",
        "epub": "book.closed",
        "mobi": "book.closed",
    ]

    /// Lowercased category keyword -> SF Symbol name (all macOS 13+ compatible).
    static let categoryKeywordMap: [String: String] = [
        // Code & engineering
        "code": "chevron.left.forwardslash.chevron.right",
        "coding": "chevron.left.forwardslash.chevron.right",
        "dev": "chevron.left.forwardslash.chevron.right",
        "development": "chevron.left.forwardslash.chevron.right",
        "programming": "chevron.left.forwardslash.chevron.right",
        "source": "chevron.left.forwardslash.chevron.right",
        "engineering": "chevron.left.forwardslash.chevron.right",
        "swift": "swift",

        // Web
        "web": "globe",
        "frontend": "globe",
        "website": "globe",
        "internet": "globe",

        // Scripts & CLI
        "script": "terminal",
        "scripts": "terminal",
        "shell": "terminal",
        "terminal": "terminal",
        "cli": "terminal",
        "automation": "terminal",

        // Documents & writing
        "doc": "doc.text",
        "docs": "doc.text",
        "document": "doc.text",
        "documents": "doc.text",
        "text": "doc.text",
        "writing": "doc.text",
        "prose": "doc.text",

        // Notes & markdown
        "note": "note.text",
        "notes": "note.text",
        "markdown": "note.text",
        "journal": "note.text",
        "wiki": "note.text",

        // Config & dotfiles
        "config": "gearshape",
        "configuration": "gearshape",
        "configs": "gearshape",
        "settings": "gearshape",
        "dotfiles": "gearshape",
        "environment": "gearshape",

        // Data & spreadsheets
        "data": "cylinder.split.1x2",
        "database": "cylinder.split.1x2",
        "databases": "cylinder.split.1x2",
        "sql": "cylinder.split.1x2",
        "analytics": "chart.bar",
        "spreadsheet": "tablecells",
        "spreadsheets": "tablecells",
        "sheet": "tablecells",
        "sheets": "tablecells",
        "table": "tablecells",
        "tables": "tablecells",
        "finance": "tablecells",

        // Media & design
        "design": "paintbrush",
        "style": "paintbrush",
        "styles": "paintbrush",
        "image": "photo",
        "images": "photo",
        "photo": "photo",
        "photos": "photo",
        "graphics": "photo",
        "art": "photo",
        "audio": "music.note",
        "music": "music.note",
        "sound": "music.note",
        "video": "film",
        "videos": "film",
        "movie": "film",
        "movies": "film",
        "film": "film",
        "media": "film",

        // Archives, security, git
        "archive": "archivebox",
        "archives": "archivebox",
        "backup": "archivebox",
        "backups": "archivebox",
        "package": "shippingbox",
        "packages": "shippingbox",
        "security": "key",
        "secret": "key",
        "secrets": "key",
        "key": "key",
        "keys": "key",
        "auth": "key",
        "git": "arrow.triangle.branch",
        "repo": "arrow.triangle.branch",

        // General organization
        "work": "briefcase",
        "office": "briefcase",
        "business": "briefcase",
        "project": "briefcase",
        "projects": "briefcase",
        "personal": "house",
        "home": "house",
        "favorite": "star",
        "favorites": "star",
        "starred": "star",
        "pinned": "pin",
        "template": "doc.on.doc",
        "templates": "doc.on.doc",
        "boilerplate": "doc.on.doc",
        "book": "book.closed",
        "books": "book.closed",
        "reading": "book.closed",
        "study": "book.closed",
    ]
}

/// Curated SF Symbol catalog and search helpers shared by the icon picker
/// for both file types and categories.
enum IconCatalog {
    struct Choice: Identifiable, Hashable {
        let symbolName: String
        let keywords: [String]
        var id: String { symbolName }
    }

    struct Section: Identifiable, Hashable {
        let id: String
        let title: String
        let choices: [Choice]
    }

    private static let documentsSection = Section(
        id: "documents",
        title: "Documents & Text",
        choices: [
            Choice(symbolName: "doc", keywords: ["file", "blank", "document", "default"]),
            Choice(symbolName: "doc.text", keywords: ["text", "txt", "plain", "log", "readme"]),
            Choice(symbolName: "doc.richtext", keywords: ["rtf", "rich", "pdf", "word", "formatted"]),
            Choice(symbolName: "doc.plaintext", keywords: ["plain", "text", "lines"]),
            Choice(symbolName: "doc.append", keywords: ["append", "draft", "document"]),
            Choice(symbolName: "doc.on.doc", keywords: ["template", "copy", "duplicate", "boilerplate"]),
            Choice(symbolName: "note.text", keywords: ["markdown", "md", "note", "notes", "journal"]),
            Choice(symbolName: "text.alignleft", keywords: ["text", "writing", "prose", "paragraph"]),
            Choice(symbolName: "text.quote", keywords: ["quote", "citation", "markdown"]),
            Choice(symbolName: "book.closed", keywords: ["book", "epub", "manual", "docs", "reading"]),
            Choice(symbolName: "newspaper", keywords: ["article", "blog", "news", "post"]),
            Choice(symbolName: "list.bullet.rectangle", keywords: ["list", "outline", "todo", "spec"]),
        ]
    )

    private static let codeSection = Section(
        id: "code",
        title: "Code & Developer",
        choices: [
            Choice(symbolName: "chevron.left.forwardslash.chevron.right", keywords: ["code", "source", "dev", "programming", "script", "xml"]),
            Choice(symbolName: "terminal", keywords: ["shell", "sh", "bash", "zsh", "cli", "command", "script"]),
            Choice(symbolName: "curlybraces", keywords: ["json", "object", "braces", "data", "code"]),
            Choice(symbolName: "swift", keywords: ["swift", "apple", "xcode", "ios", "macos"]),
            Choice(symbolName: "arrow.triangle.branch", keywords: ["git", "gitignore", "branch", "version"]),
            Choice(symbolName: "hammer", keywords: ["build", "make", "compile", "xcode", "tool"]),
            Choice(symbolName: "wrench.and.screwdriver", keywords: ["tools", "utility", "fix", "dev"]),
            Choice(symbolName: "cpu", keywords: ["hardware", "binary", "system", "asm", "chip"]),
            Choice(symbolName: "memorychip", keywords: ["memory", "ram", "wasm", "chip"]),
            Choice(symbolName: "ant", keywords: ["bug", "debug", "test", "qa"]),
            Choice(symbolName: "ladybug", keywords: ["bug", "debug", "test"]),
            Choice(symbolName: "shippingbox", keywords: ["package", "module", "dependency", "npm", "cargo"]),
            Choice(symbolName: "server.rack", keywords: ["server", "backend", "infra", "docker", "devops"]),
            Choice(symbolName: "network", keywords: ["network", "api", "http", "remote"]),
            Choice(symbolName: "externaldrive", keywords: ["disk", "storage", "backup", "drive"]),
        ]
    )

    private static let dataConfigSection = Section(
        id: "data",
        title: "Data & Config",
        choices: [
            Choice(symbolName: "gearshape", keywords: ["config", "yaml", "yml", "toml", "ini", "settings", "dotfiles"]),
            Choice(symbolName: "slider.horizontal.3", keywords: ["preferences", "options", "settings", "env"]),
            Choice(symbolName: "key", keywords: ["env", "secret", "password", "auth", "token", "pem", "ssh"]),
            Choice(symbolName: "lock.doc", keywords: ["lock", "lockfile", "secure", "encrypted"]),
            Choice(symbolName: "lock", keywords: ["private", "security", "secret", "encrypted"]),
            Choice(symbolName: "shield", keywords: ["security", "policy", "cert", "certificate"]),
            Choice(symbolName: "eye.slash", keywords: ["hidden", "ignore", "dotfile", "private"]),
            Choice(symbolName: "tablecells", keywords: ["csv", "tsv", "excel", "spreadsheet", "sheet", "table"]),
            Choice(symbolName: "chart.bar", keywords: ["chart", "analytics", "report", "metrics", "data"]),
            Choice(symbolName: "cylinder.split.1x2", keywords: ["database", "sql", "sqlite", "db", "graphql"]),
            Choice(symbolName: "number", keywords: ["number", "hash", "markdown", "math"]),
            Choice(symbolName: "at", keywords: ["email", "contact", "mention"]),
        ]
    )

    private static let mediaSection = Section(
        id: "media",
        title: "Web & Media",
        choices: [
            Choice(symbolName: "globe", keywords: ["html", "web", "site", "frontend", "url"]),
            Choice(symbolName: "safari", keywords: ["browser", "web", "link"]),
            Choice(symbolName: "link", keywords: ["url", "shortcut", "webloc", "bookmark"]),
            Choice(symbolName: "paintbrush", keywords: ["css", "scss", "style", "design", "theme", "art"]),
            Choice(symbolName: "photo", keywords: ["image", "png", "jpg", "svg", "picture", "graphics"]),
            Choice(symbolName: "camera", keywords: ["photo", "raw", "media"]),
            Choice(symbolName: "music.note", keywords: ["audio", "mp3", "wav", "sound", "music"]),
            Choice(symbolName: "waveform", keywords: ["audio", "voice", "podcast", "sound"]),
            Choice(symbolName: "film", keywords: ["video", "mp4", "mov", "movie", "media"]),
            Choice(symbolName: "play.rectangle", keywords: ["presentation", "slides", "keynote", "ppt", "video"]),
            Choice(symbolName: "cube", keywords: ["3d", "model", "usdz", "obj", "blender"]),
            Choice(symbolName: "textformat", keywords: ["font", "ttf", "otf", "woff", "typography"]),
        ]
    )

    private static let categoriesSection = Section(
        id: "categories",
        title: "Folders & General",
        choices: [
            Choice(symbolName: "folder", keywords: ["folder", "category", "group", "directory", "default"]),
            Choice(symbolName: "folder.badge.plus", keywords: ["folder", "new", "category", "group"]),
            Choice(symbolName: "tray", keywords: ["inbox", "drawer", "collection", "category"]),
            Choice(symbolName: "archivebox", keywords: ["archive", "backup", "storage", "box"]),
            Choice(symbolName: "doc.zipper", keywords: ["zip", "tar", "gz", "archive", "compressed"]),
            Choice(symbolName: "briefcase", keywords: ["work", "office", "business", "project"]),
            Choice(symbolName: "house", keywords: ["home", "personal"]),
            Choice(symbolName: "building.2", keywords: ["company", "work", "enterprise"]),
            Choice(symbolName: "star", keywords: ["favorite", "starred", "important", "featured"]),
            Choice(symbolName: "heart", keywords: ["favorite", "personal", "love"]),
            Choice(symbolName: "bookmark", keywords: ["saved", "bookmark", "reference"]),
            Choice(symbolName: "tag", keywords: ["tag", "label", "category"]),
            Choice(symbolName: "flag", keywords: ["flag", "priority", "milestone"]),
            Choice(symbolName: "pin", keywords: ["pinned", "sticky", "quick"]),
            Choice(symbolName: "paperclip", keywords: ["attachment", "misc"]),
            Choice(symbolName: "envelope", keywords: ["mail", "email", "eml", "message"]),
            Choice(symbolName: "calendar", keywords: ["calendar", "ics", "event", "schedule", "date"]),
            Choice(symbolName: "person.crop.rectangle", keywords: ["contact", "vcard", "vcf", "profile"]),
            Choice(symbolName: "clock", keywords: ["recent", "time", "log", "schedule"]),
            Choice(symbolName: "sparkles", keywords: ["ai", "prompt", "magic", "new"]),
            Choice(symbolName: "bolt", keywords: ["quick", "fast", "action", "power"]),
            Choice(symbolName: "flame", keywords: ["hot", "trending", "priority"]),
            Choice(symbolName: "leaf", keywords: ["nature", "minimal", "clean"]),
            Choice(symbolName: "lightbulb", keywords: ["idea", "ideas", "brainstorm", "notes"]),
            Choice(symbolName: "square.and.pencil", keywords: ["new", "edit", "compose", "write"]),
        ]
    )

    /// Returns catalog sections ordered appropriately for the given subject.
    static func sections(for subject: IconSubject) -> [Section] {
        switch subject {
        case .fileType:
            return [documentsSection, codeSection, dataConfigSection, mediaSection, categoriesSection]
        case .category:
            return [categoriesSection, documentsSection, codeSection, dataConfigSection, mediaSection]
        }
    }

    /// All curated symbol names across every section.
    static var allSymbols: [String] {
        sections(for: .fileType(ext: "")).flatMap { $0.choices.map(\.symbolName) }
    }

    private static let allSymbolSet: Set<String> = Set(allSymbols)

    /// Filters catalog sections by a search query matching either the SF Symbol
    /// name or any associated keyword.
    static func filteredSections(matching rawQuery: String, for subject: IconSubject) -> [Section] {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let ordered = sections(for: subject)
        guard !query.isEmpty else { return ordered }

        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return ordered.compactMap { section in
            let matches = section.choices.filter { choice in
                let symbolLower = choice.symbolName.lowercased()
                return terms.allSatisfy { term in
                    symbolLower.contains(term)
                        || choice.keywords.contains { $0.contains(term) }
                }
            }
            guard !matches.isEmpty else { return nil }
            return Section(id: section.id, title: section.title, choices: matches)
        }
    }

    /// If the user typed an exact valid SF Symbol name that isn't already in
    /// the curated catalog, returns that symbol name so the picker can offer it.
    static func exactCustomSymbol(
        for rawQuery: String,
        isAvailable: (String) -> Bool = IconResolver.isSymbolAvailable
    ) -> String? {
        guard let trimmed = IconResolver.normalizedCustomSymbol(rawQuery),
              !allSymbolSet.contains(trimmed),
              isAvailable(trimmed) else { return nil }
        return trimmed
    }
}
