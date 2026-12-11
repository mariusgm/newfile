import XCTest

/// Pins where a right-click on Finder items creates its file (issue #31): beside the items, never
/// inside a clicked folder, and nowhere when the folder is ambiguous.
final class ItemMenuTargetTests: XCTestCase {

    private let window = URL(fileURLWithPath: "/Users/u/Projects", isDirectory: true)
    private var file: URL { window.appendingPathComponent("notes.txt") }
    private var folder: URL { window.appendingPathComponent("src", isDirectory: true) }
    private var other: URL { window.appendingPathComponent("b.md") }

    private let allDirs: (URL) -> Bool = { _ in true }

    private func resolve(_ target: URL?, _ selected: [URL],
                         isDirectory: ((URL) -> Bool)? = nil) -> String? {
        ItemMenuTarget.directory(target: target, selected: selected,
                                 isDirectory: isDirectory ?? allDirs)?.path
    }

    // MARK: Current Finder shape: targetedURL = the window's folder

    func testCurrentShape_file_landsInWindowFolder() {
        XCTAssertEqual(resolve(window, [file]), window.path)
    }

    func testCurrentShape_folder_landsBesideItNeverInside() {
        XCTAssertEqual(resolve(window, [folder]), window.path)
    }

    func testCurrentShape_mixedMultiSelection_landsInWindowFolder() {
        XCTAssertEqual(resolve(window, [file, folder, other]), window.path)
    }

    // MARK: targetedURL = the clicked item (described for older macOS): window folder unprovable

    func testTargetIsClickedFile_noRows() {
        XCTAssertNil(resolve(file, [file]))
    }

    func testTargetIsClickedFolder_noRows_neverInside() {
        XCTAssertNil(resolve(folder, [folder, file]))
    }

    func testTargetIsClickedItemInsideExpandedSubfolder_noRows() {
        // Window shows `window`; the clicked row sits in an expanded `src`. Creating in `src` would not be
        // the folder the window shows, and in this shape the two can't be told apart.
        let nested = folder.appendingPathComponent("main.swift")
        XCTAssertNil(resolve(nested, [nested]))
    }

    // MARK: Ambiguous: no rows

    func testItemsFromSeveralFolders_noRows() {
        // Search results / Recents mixing folders.
        let elsewhere = URL(fileURLWithPath: "/Users/u/Downloads/x.pdf")
        XCTAssertNil(resolve(window, [file, elsewhere]))
    }

    func testNoTargetedURL_noRows() {
        XCTAssertNil(resolve(nil, [file]))
    }

    func testEmptySelection_noRows() {
        XCTAssertNil(resolve(window, []))
    }

    func testTargetIsUnrelatedFolder_noRows() {
        // e.g. a search scope above the item's folder.
        let scope = URL(fileURLWithPath: "/Users/u", isDirectory: true)
        XCTAssertNil(resolve(scope, [file]))
    }

    func testItemInsideExpandedSubfolder_noRows() {
        // List view with a disclosure triangle open: the window shows `window`, the item sits in `src`.
        // Not guessed in this release.
        let nested = folder.appendingPathComponent("main.swift")
        XCTAssertNil(resolve(window, [nested]))
    }

    func testParentNotAnExistingFolder_noRows() {
        XCTAssertNil(resolve(window, [file], isDirectory: { _ in false }))
    }

    // MARK: URL spelling

    func testTrailingSlashAndDotSegments_sameFolder() {
        let spelled = URL(fileURLWithPath: "/Users/u/Projects/./")
        XCTAssertEqual(resolve(spelled, [file]), window.path)
        let noSlash = URL(fileURLWithPath: "/Users/u/Projects", isDirectory: false)
        XCTAssertEqual(resolve(noSlash, [folder]), window.path)
    }

    // MARK: Real file system

    func testDefaultDirectoryCheck_onRealFolders() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ItemMenuTargetTests-\(UUID().uuidString)", isDirectory: true)
        let sub = root.appendingPathComponent("sub", isDirectory: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let txt = root.appendingPathComponent("a.txt")
        try Data().write(to: txt)

        XCTAssertEqual(ItemMenuTarget.directory(target: root, selected: [txt, sub])?.standardizedFileURL.path,
                       root.standardizedFileURL.path)
        let gone = root.appendingPathComponent("missing", isDirectory: true)
        XCTAssertNil(ItemMenuTarget.directory(target: gone, selected: [gone.appendingPathComponent("f.txt")]))
    }
}
