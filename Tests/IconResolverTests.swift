import AppKit
import XCTest

final class IconResolverTests: XCTestCase {

    // MARK: - Built-in file types

    func testInferredSymbol_builtInPresets() {
        let expected: [String: String] = [
            "txt": "doc.text",
            "md": "note.text",
            "env": "key",
            "json": "curlybraces",
            "yml": "gearshape",
            "sh": "terminal",
            "gitignore": "arrow.triangle.branch",
            "html": "globe",
            "rtf": "doc.richtext",
        ]

        for preset in SeedPresets.builtIns {
            XCTAssertNil(preset.iconName, "built-in .\(preset.ext) should default to automatic inference")
            XCTAssertEqual(
                preset.resolvedIconName,
                expected[preset.ext],
                "unexpected inferred icon for built-in .\(preset.ext)"
            )
        }
    }

    // MARK: - File type inference

    func testInferredSymbol_curatedExtensionsAndNormalization() {
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "swift")), "swift")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "  .SWIFT  ")), "swift")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "py")), "chevron.left.forwardslash.chevron.right")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "R")), "chevron.left.forwardslash.chevron.right")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "csv")), "tablecells")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "sql")), "cylinder.split.1x2")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "css")), "paintbrush")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "png")), "photo")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "mp3")), "music.note")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "mp4")), "film")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "zip")), "doc.zipper")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "key")), "play.rectangle")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "pages")), "doc.richtext")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "numbers")), "tablecells")
    }

    func testInferredSymbol_compoundExtensions() {
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "d.ts")), "chevron.left.forwardslash.chevron.right")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "spec.ts")), "chevron.left.forwardslash.chevron.right")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "tar.gz")), "doc.zipper")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "env.local")), "key")
    }

    func testInferredSymbol_utTypeFallback() {
        // Extensions not listed in `extensionSymbolMap` should still resolve via UTType.
        XCTAssertNil(IconResolver.extensionSymbolMap["applescript"])
        XCTAssertEqual(
            IconResolver.inferredSymbol(for: .fileType(ext: "applescript")),
            "chevron.left.forwardslash.chevron.right"
        )

        XCTAssertNil(IconResolver.extensionSymbolMap["caf"])
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "caf")), "music.note")
    }

    func testInferredSymbol_unknownOrEmptyFileTypeFallsBackToDefault() {
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "")), IconResolver.defaultFileTypeSymbol)
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "   ")), IconResolver.defaultFileTypeSymbol)
        XCTAssertEqual(IconResolver.inferredSymbol(for: .fileType(ext: "zzz_unknown_ext")), IconResolver.defaultFileTypeSymbol)
    }

    // MARK: - Category inference

    func testInferredSymbol_categories() {
        XCTAssertEqual(IconResolver.inferredSymbol(for: .category(name: "Web")), "globe")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .category(name: "Code")), "chevron.left.forwardslash.chevron.right")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .category(name: "Shell Scripts")), "terminal")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .category(name: "My Notes")), "note.text")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .category(name: "Config Files")), "gearshape")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .category(name: "Work Projects")), "briefcase")
        XCTAssertEqual(IconResolver.inferredSymbol(for: .category(name: "Favorites")), "star")
    }

    func testInferredSymbol_unknownOrEmptyCategoryFallsBackToFolder() {
        XCTAssertEqual(IconResolver.inferredSymbol(for: .category(name: "")), IconResolver.defaultCategorySymbol)
        XCTAssertEqual(IconResolver.inferredSymbol(for: .category(name: "   ")), IconResolver.defaultCategorySymbol)
        XCTAssertEqual(IconResolver.inferredSymbol(for: .category(name: "Miscellaneous")), IconResolver.defaultCategorySymbol)
    }

    // MARK: - Resolution & overrides

    func testResolveSymbol_customOverrideWinsWhenAvailable() {
        let resolved = IconResolver.resolveSymbol(
            custom: "star",
            for: .fileType(ext: "txt"),
            isAvailable: { $0 == "star" || $0 == "doc.text" }
        )
        XCTAssertEqual(resolved, "star")
    }

    func testResolveSymbol_blankCustomFallsBackToInferred() {
        let resolved = IconResolver.resolveSymbol(
            custom: "   ",
            for: .fileType(ext: "json"),
            isAvailable: { _ in true }
        )
        XCTAssertEqual(resolved, "curlybraces")
    }

    func testResolveSymbol_unavailableCustomFallsBackToInferredThenDefault() {
        let fallbackToInferred = IconResolver.resolveSymbol(
            custom: "not.a.real.symbol",
            for: .fileType(ext: "sh"),
            isAvailable: { $0 == "terminal" }
        )
        XCTAssertEqual(fallbackToInferred, "terminal")

        let fallbackToDefault = IconResolver.resolveSymbol(
            custom: "not.a.real.symbol",
            for: .category(name: "Web"),
            isAvailable: { $0 == IconResolver.defaultCategorySymbol }
        )
        XCTAssertEqual(fallbackToDefault, IconResolver.defaultCategorySymbol)
    }

    // MARK: - IconRepresentable (FileTypeEntry & Category)

    private struct MockCategory: IconRepresentable {
        var name: String
        var iconName: String?
        var iconSubject: IconSubject { .category(name: name) }
    }

    func testIconRepresentable_worksIdenticallyForFileTypesAndCategories() {
        var fileType = FileTypeEntry(ext: "py", baseName: "script", displayName: "New Python")
        XCTAssertFalse(fileType.hasCustomIcon)
        XCTAssertEqual(fileType.resolvedIconName, "chevron.left.forwardslash.chevron.right")

        fileType.iconName = "flame"
        XCTAssertTrue(fileType.hasCustomIcon)
        XCTAssertEqual(fileType.resolvedIconName, "flame")

        fileType.iconName = nil
        XCTAssertFalse(fileType.hasCustomIcon)
        XCTAssertEqual(fileType.resolvedIconName, "chevron.left.forwardslash.chevron.right")

        var category = MockCategory(name: "Web Dev", iconName: nil)
        XCTAssertFalse(category.hasCustomIcon)
        XCTAssertEqual(category.inferredIconName, "globe")
        XCTAssertEqual(category.resolvedIconName, "globe")

        category.iconName = "sparkles"
        XCTAssertTrue(category.hasCustomIcon)
        XCTAssertEqual(category.resolvedIconName, "sparkles")

        let img = IconResolver.menuImage(for: category, accessibilityDescription: category.name)
        XCTAssertGreaterThan(img.size.width, 0)
    }

    func testMenuImage_isSquareAndRespectsLightAndDarkAppearance() throws {
        let dark = try XCTUnwrap(NSAppearance(named: .darkAqua))
        let light = try XCTUnwrap(NSAppearance(named: .aqua))

        // Narrow portrait, wide landscape, and presentation symbols must all
        // land in a square 16×16 canvas and survive FinderSync XPC secure coding.
        for symbol in ["doc.text", "chevron.left.forwardslash.chevron.right", "play.rectangle"] {
            let image = IconResolver.menuImage(symbolName: symbol, accessibilityDescription: symbol, appearance: dark)
            XCTAssertEqual(image.size, NSSize(width: IconResolver.menuIconSize, height: IconResolver.menuIconSize))

            let archived = try NSKeyedArchiver.archivedData(withRootObject: image, requiringSecureCoding: true)
            let unarchived = try NSKeyedUnarchiver.unarchivedObject(ofClass: NSImage.self, from: archived)
            XCTAssertNotNil(unarchived)
            XCTAssertEqual(unarchived?.size, NSSize(width: IconResolver.menuIconSize, height: IconResolver.menuIconSize))
        }

        // Verify actual rendered glyph brightness: white in Dark Mode, dark in Light Mode.
        let darkImage = IconResolver.menuImage(symbolName: "square.and.pencil", appearance: dark)
        let lightImage = IconResolver.menuImage(symbolName: "square.and.pencil", appearance: light)
        XCTAssertGreaterThan(averageOpaqueLuminance(of: darkImage), 0.85, "Dark Mode menu icon should render white")
        XCTAssertLessThan(averageOpaqueLuminance(of: lightImage), 0.25, "Light Mode menu icon should render dark")
    }

    private func averageOpaqueLuminance(of image: NSImage) -> CGFloat {
        guard let rep = image.representations.compactMap({ $0 as? NSBitmapImageRep }).first else {
            return -1
        }
        var total: CGFloat = 0
        var count: CGFloat = 0
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                      color.alphaComponent > 0.5 else { continue }
                let lum = 0.299 * color.redComponent + 0.587 * color.greenComponent + 0.114 * color.blueComponent
                total += lum
                count += 1
            }
        }
        return count > 0 ? total / count : -1
    }

    // MARK: - Catalog & SF Symbol availability

    func testAllReferencedSymbolsExistOnSystem() {
        var symbols = Set<String>()
        symbols.insert(IconResolver.defaultFileTypeSymbol)
        symbols.insert(IconResolver.defaultCategorySymbol)
        symbols.formUnion(IconResolver.extensionSymbolMap.values)
        symbols.formUnion(IconResolver.categoryKeywordMap.values)
        symbols.formUnion(IconCatalog.allSymbols)

        for symbol in symbols.sorted() {
            XCTAssertTrue(
                IconResolver.isSymbolAvailable(symbol),
                "SF Symbol '\(symbol)' is not available on this macOS version"
            )
        }
    }

    func testCatalog_ordersSectionsBySubject() {
        XCTAssertEqual(IconCatalog.sections(for: .fileType(ext: "txt")).first?.id, "documents")
        XCTAssertEqual(IconCatalog.sections(for: .category(name: "Work")).first?.id, "categories")
    }

    func testCatalog_searchMatchesKeywordsAndSymbolNames() {
        let keywordMatches = IconCatalog.filteredSections(matching: "markdown", for: .fileType(ext: "md"))
            .flatMap { $0.choices.map(\.symbolName) }
        XCTAssertTrue(keywordMatches.contains("note.text"))

        let nameMatches = IconCatalog.filteredSections(matching: "curlybraces", for: .fileType(ext: "json"))
            .flatMap { $0.choices.map(\.symbolName) }
        XCTAssertEqual(nameMatches, ["curlybraces"])

        let emptyMatches = IconCatalog.filteredSections(matching: "definitely_no_such_icon_xyz", for: .fileType(ext: ""))
        XCTAssertTrue(emptyMatches.isEmpty)
    }

    func testCatalog_exactCustomSymbolOffersNonCuratedValidSymbols() {
        // "doc" is already curated -> nil so we don't duplicate it.
        XCTAssertNil(IconCatalog.exactCustomSymbol(for: "doc"))
        // Invalid symbol -> nil.
        XCTAssertNil(IconCatalog.exactCustomSymbol(for: "not.a.valid.sf.symbol.xyz"))
        // Valid macOS SF Symbol not in curated list -> returned.
        XCTAssertEqual(IconCatalog.exactCustomSymbol(for: "tortoise"), "tortoise")
    }
}
