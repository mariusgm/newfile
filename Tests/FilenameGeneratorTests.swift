import XCTest
// Shared/ source files are compiled directly into this test target,
// so types like FileTypeEntry / SettingsStore are accessible without
// @testable import NewFile (test target is standalone & unsigned).

final class FilenameGeneratorTests: XCTestCase {

    func testNonEmptyBaseName_noCollision_returnsBareName() {
        let exists: (URL) -> Bool = { _ in false }
        let dir = URL(fileURLWithPath: "/tmp")
        let url = FilenameGenerator.uniqueFileURL(
            in: dir, baseName: "New Text File", ext: "txt", fileExists: exists
        )
        XCTAssertEqual(url.lastPathComponent, "New Text File.txt")
    }

    func testNonEmptyBaseName_oneCollision_returnsTwo() {
        let dir = URL(fileURLWithPath: "/tmp")
        let exists: (URL) -> Bool = { $0.lastPathComponent == "New Text File.txt" }
        let url = FilenameGenerator.uniqueFileURL(
            in: dir, baseName: "New Text File", ext: "txt", fileExists: exists
        )
        XCTAssertEqual(url.lastPathComponent, "New Text File 2.txt")
    }

    func testNonEmptyBaseName_threeCollisions_returnsFour() {
        let dir = URL(fileURLWithPath: "/tmp")
        let taken: Set<String> = ["x.txt", "x 2.txt", "x 3.txt"]
        let exists: (URL) -> Bool = { taken.contains($0.lastPathComponent) }
        let url = FilenameGenerator.uniqueFileURL(
            in: dir, baseName: "x", ext: "txt", fileExists: exists
        )
        XCTAssertEqual(url.lastPathComponent, "x 4.txt")
    }

    func testEmptyBaseName_noCollision_returnsDotExt() {
        let exists: (URL) -> Bool = { _ in false }
        let dir = URL(fileURLWithPath: "/tmp")
        let url = FilenameGenerator.uniqueFileURL(
            in: dir, baseName: "", ext: "env", fileExists: exists
        )
        XCTAssertEqual(url.lastPathComponent, ".env")
    }

    func testEmptyBaseName_oneCollision_returnsDotExtSpaceTwo() {
        let dir = URL(fileURLWithPath: "/tmp")
        let exists: (URL) -> Bool = { $0.lastPathComponent == ".env" }
        let url = FilenameGenerator.uniqueFileURL(
            in: dir, baseName: "", ext: "env", fileExists: exists
        )
        XCTAssertEqual(url.lastPathComponent, ".env 2")
    }

    func testEmptyBaseName_gitignore_returnsDotGitignore() {
        let exists: (URL) -> Bool = { _ in false }
        let dir = URL(fileURLWithPath: "/tmp")
        let url = FilenameGenerator.uniqueFileURL(
            in: dir, baseName: "", ext: "gitignore", fileExists: exists
        )
        XCTAssertEqual(url.lastPathComponent, ".gitignore")
    }

    // MARK: - Redundant-extension guard (.env.env / data.json.json)

    func testBaseNameEqualToDotExt_becomesDotfile() {
        let url = FilenameGenerator.uniqueFileURL(
            in: URL(fileURLWithPath: "/tmp"), baseName: ".env", ext: "env",
            fileExists: { _ in false })
        XCTAssertEqual(url.lastPathComponent, ".env")
    }

    func testBaseNameWithFullFilename_stripsDuplicateExtension() {
        let url = FilenameGenerator.uniqueFileURL(
            in: URL(fileURLWithPath: "/tmp"), baseName: "data.json", ext: "json",
            fileExists: { _ in false })
        XCTAssertEqual(url.lastPathComponent, "data.json")
    }

    func testBaseNameSuffixStrip_isCaseInsensitive() {
        let url = FilenameGenerator.uniqueFileURL(
            in: URL(fileURLWithPath: "/tmp"), baseName: "Data.JSON", ext: "json",
            fileExists: { _ in false })
        XCTAssertEqual(url.lastPathComponent, "Data.json")
    }

    func testNormalBaseName_unchangedByGuard() {
        let url = FilenameGenerator.uniqueFileURL(
            in: URL(fileURLWithPath: "/tmp"), baseName: "config", ext: "yml",
            fileExists: { _ in false })
        XCTAssertEqual(url.lastPathComponent, "config.yml")
    }

    // Issue #7: the extension's case reaches the filename unchanged.
    func testUppercaseExtension_keptInFilename() {
        let url = FilenameGenerator.uniqueFileURL(
            in: URL(fileURLWithPath: "/tmp"), baseName: "Untitled", ext: "R",
            fileExists: { _ in false })
        XCTAssertEqual(url.lastPathComponent, "Untitled.R")
    }

    func testUppercaseExtension_redundantSuffixStrippedIgnoringCase() {
        let url = FilenameGenerator.uniqueFileURL(
            in: URL(fileURLWithPath: "/tmp"), baseName: "analysis.r", ext: "R",
            fileExists: { _ in false })
        XCTAssertEqual(url.lastPathComponent, "analysis.R")
    }

    // MARK: - Settings preview (0.2.6): must match what Finder creates

    /// The preview and file creation share one naming rule: for any field
    /// values, the preview equals the first file uniqueFileURL returns.
    func testPreview_matchesFirstCreatedFile() {
        let dir = URL(fileURLWithPath: "/tmp")
        let cases: [(String, String)] = [
            ("Untitled", "txt"), ("", "env"), ("Untitled", "R"),
            ("data.json", "json"), ("data.JSON", "json"), (".env", "env"),
            ("notes.md", "txt"), (" ", "txt"), ("Rproj", "Rproj"),
            ("Untitled ", "md"), ("a/b", "txt"), ("../up", "txt"),
        ]
        for (base, ext) in cases {
            let created = FilenameGenerator.uniqueFileURL(
                in: dir, baseName: base, ext: ext, fileExists: { _ in false }
            ).lastPathComponent
            XCTAssertEqual(FilenameGenerator.preview(baseName: base, ext: ext)?.filename,
                           created, "base=\(base) ext=\(ext)")
        }
    }

    func testPreview_ordinaryName() {
        XCTAssertEqual(FilenameGenerator.preview(baseName: "Untitled", ext: "txt"),
                       .init(filename: "Untitled.txt", isHidden: false))
    }

    func testPreview_blankBaseName_isHiddenDotfile() {
        XCTAssertEqual(FilenameGenerator.preview(baseName: "", ext: "env"),
                       .init(filename: ".env", isHidden: true))
    }

    func testPreview_uppercaseExtension_keepsCase() {
        XCTAssertEqual(FilenameGenerator.preview(baseName: "Untitled", ext: "R")?.filename,
                       "Untitled.R")
    }

    func testPreview_baseNameAlreadyHasExtension_notDoubled() {
        XCTAssertEqual(FilenameGenerator.preview(baseName: "data.json", ext: "json")?.filename,
                       "data.json")
        XCTAssertEqual(FilenameGenerator.preview(baseName: ".env", ext: "env"),
                       .init(filename: ".env", isHidden: true))
    }

    func testPreview_dotLeadingBaseName_isHidden() {
        XCTAssertEqual(FilenameGenerator.preview(baseName: ".gitignore", ext: "txt"),
                       .init(filename: ".gitignore.txt", isHidden: true))
    }

    func testPreview_invalidExtension_makesNoClaim() {
        XCTAssertNil(FilenameGenerator.preview(baseName: "Untitled", ext: ""))
        XCTAssertNil(FilenameGenerator.preview(baseName: "Untitled", ext: "a b"))
        XCTAssertNil(FilenameGenerator.preview(baseName: "Untitled", ext: String(repeating: "x", count: 17)))
    }

    // MARK: - Default filenames that aren't usable as typed (0.2.6)

    func testTrailingSpaces_dropped_leadingKept() {
        XCTAssertEqual(FilenameGenerator.filename(baseName: "Untitled ", ext: "md"), "Untitled.md")
        XCTAssertEqual(FilenameGenerator.filename(baseName: "Untitled ", ext: "md", index: 2), "Untitled 2.md")
        XCTAssertEqual(FilenameGenerator.filename(baseName: "data.json ", ext: "json"), "data.json")
        XCTAssertEqual(FilenameGenerator.filename(baseName: "data .json", ext: "json"), "data.json")
        XCTAssertEqual(FilenameGenerator.filename(baseName: " notes", ext: "txt"), " notes.txt")
        XCTAssertEqual(FilenameGenerator.filename(baseName: "my notes", ext: "txt"), "my notes.txt")
    }

    func testOnlySpaces_isBlank() {
        XCTAssertEqual(FilenameGenerator.preview(baseName: "  ", ext: "env"),
                       .init(filename: ".env", isHidden: true))
    }

    func testPathSeparator_becomesDash_inPreviewToo() {
        XCTAssertEqual(FilenameGenerator.preview(baseName: "2026/12", ext: "txt")?.filename, "2026-12.txt")
    }

    /// The real create path: a saved name with "/" still makes a file, in the
    /// target folder itself, whether or not a matching subfolder exists.
    func testPathSeparator_fileLandsInTheTargetFolder() throws {
        let fm = FileManager.default
        let parent = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let dir = parent.appendingPathComponent("target")
        try fm.createDirectory(at: dir.appendingPathComponent("a"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: parent) }
        for base in ["a/b", "missing/b", "../up", "/abs"] {
            let url = FilenameGenerator.uniqueFileURL(in: dir, baseName: base, ext: "txt")
            try Data().write(to: url, options: [.withoutOverwriting])
            XCTAssertEqual(url.standardizedFileURL.deletingLastPathComponent().path,
                           dir.standardizedFileURL.path, base)
        }
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: dir.path).sorted(),
                       ["-abs.txt", "..-up.txt", "a", "a-b.txt", "missing-b.txt"])
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: dir.appendingPathComponent("a").path), [])
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: parent.path), ["target"])
    }

    func testFilename_numberedCandidates_unchanged() {
        XCTAssertEqual(FilenameGenerator.filename(baseName: "x", ext: "txt", index: 2), "x 2.txt")
        XCTAssertEqual(FilenameGenerator.filename(baseName: "", ext: "env", index: 3), ".env 3")
    }
}
