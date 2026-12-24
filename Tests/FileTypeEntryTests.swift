import XCTest
// Shared/ source files are compiled directly into this test target,
// so types like FileTypeEntry / SettingsStore are accessible without
// @testable import NewFile (test target is standalone & unsigned).

final class FileTypeEntryTests: XCTestCase {

    // MARK: - Validation

    func testValidate_simpleExtension_returnsTrimmed() {
        XCTAssertEqual(try FileTypeEntry.validateExtension("md"), "md")
        XCTAssertEqual(try FileTypeEntry.validateExtension(".md"), "md")
        XCTAssertEqual(try FileTypeEntry.validateExtension("  .md  "), "md")
    }

    // Issue #7: `.R` used to be saved as `.r`, so files came out as `Untitled.r`.
    func testValidate_keepsUppercase() {
        XCTAssertEqual(try FileTypeEntry.validateExtension("R"), "R")
        XCTAssertEqual(try FileTypeEntry.validateExtension(".Rproj"), "Rproj")
        XCTAssertEqual(try FileTypeEntry.validateExtension("  .MD  "), "MD")
    }

    func testValidate_compoundExtensionsAllowed() {
        XCTAssertEqual(try FileTypeEntry.validateExtension("tar.gz"), "tar.gz")
        XCTAssertEqual(try FileTypeEntry.validateExtension("d.ts"), "d.ts")
    }

    func testValidate_rejectsEmpty() {
        XCTAssertThrowsError(try FileTypeEntry.validateExtension("")) { err in
            XCTAssertEqual(err as? FileTypeEntry.ValidationError, .empty)
        }
        XCTAssertThrowsError(try FileTypeEntry.validateExtension("   ")) { err in
            XCTAssertEqual(err as? FileTypeEntry.ValidationError, .empty)
        }
        XCTAssertThrowsError(try FileTypeEntry.validateExtension(".")) { err in
            XCTAssertEqual(err as? FileTypeEntry.ValidationError, .empty)
        }
    }

    func testValidate_rejectsBadChars() {
        XCTAssertThrowsError(try FileTypeEntry.validateExtension("md!"))
        XCTAssertThrowsError(try FileTypeEntry.validateExtension("a b"))
        XCTAssertThrowsError(try FileTypeEntry.validateExtension("a/b"))
    }

    func testValidate_rejectsTooLong() {
        XCTAssertThrowsError(try FileTypeEntry.validateExtension(String(repeating: "a", count: 17)))
        XCTAssertNoThrow(try FileTypeEntry.validateExtension(String(repeating: "a", count: 16)))
    }

    // MARK: - Codable

    func testCodable_roundTripsAllFields() throws {
        let id = UUID()
        let categoryID = UUID()
        let original = FileTypeEntry(
            id: id, ext: "md", baseName: "Untitled",
            displayName: "New Markdown", template: "# Hello\n",
            enabled: true, isBuiltIn: false, categoryID: categoryID
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(FileTypeEntry.self, from: data)
        XCTAssertEqual(decoded, original)
    }

    func testCodable_decodesLegacyJSONWithoutCategoryID() throws {
        let id = UUID()
        let json = """
        {
            "id": "\(id.uuidString)",
            "ext": "json",
            "baseName": "data",
            "displayName": "New JSON",
            "template": "",
            "enabled": true,
            "isBuiltIn": true
        }
        """
        let decoded = try JSONDecoder().decode(FileTypeEntry.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.id, id)
        XCTAssertEqual(decoded.ext, "json")
        XCTAssertNil(decoded.categoryID)
    }

    // MARK: - Categories & Menu Grouping

    func testCategoryMenuTitle_trimsWhitespaceAndRejectsBlank() {
        XCTAssertEqual(FileTypeCategory(name: "  dev  ").menuTitle, "dev")
        XCTAssertNil(FileTypeCategory(name: "").menuTitle)
        XCTAssertNil(FileTypeCategory(name: "   \n ").menuTitle)
    }

    func testMenuGrouping_separatesTopLevelAndCategoriesInOrder() {
        let dev = FileTypeCategory(name: "dev")
        let docs = FileTypeCategory(name: "documents")

        let entries = [
            FileTypeEntry(ext: "txt", baseName: "New Text File", displayName: "New Text File", enabled: true, isBuiltIn: true),
            FileTypeEntry(ext: "json", baseName: "data", displayName: "New JSON", enabled: true, isBuiltIn: true, categoryID: dev.id),
            FileTypeEntry(ext: "pages", baseName: "Untitled", displayName: "New Pages", enabled: true, isBuiltIn: false, categoryID: docs.id),
            FileTypeEntry(ext: "md", baseName: "Untitled", displayName: "New Markdown", enabled: true, isBuiltIn: true),
            FileTypeEntry(ext: "yml", baseName: "config", displayName: "New YAML", enabled: true, isBuiltIn: true, categoryID: dev.id),
            FileTypeEntry(ext: "numbers", baseName: "Untitled", displayName: "New Numbers", enabled: true, isBuiltIn: false, categoryID: docs.id),
            FileTypeEntry(ext: "sh", baseName: "script", displayName: "New Shell Script", enabled: true, isBuiltIn: true, categoryID: dev.id),
        ]

        let grouping = FileTypeMenuGrouping.build(entries: entries, categories: [dev, docs])

        XCTAssertEqual(grouping.topLevel.map(\.ext), ["txt", "md"])
        XCTAssertEqual(grouping.sections.map(\.title), ["dev", "documents"])
        XCTAssertEqual(grouping.sections[0].entries.map(\.ext), ["json", "yml", "sh"])
        XCTAssertEqual(grouping.sections[1].entries.map(\.ext), ["pages", "numbers"])
    }

    func testMenuGrouping_omitsDisabledEntriesAndEmptyCategories() {
        let dev = FileTypeCategory(name: "dev")
        let empty = FileTypeCategory(name: "empty")
        let allDisabled = FileTypeCategory(name: "inactive")

        let entries = [
            FileTypeEntry(ext: "json", baseName: "data", displayName: "New JSON", enabled: true, isBuiltIn: true, categoryID: dev.id),
            FileTypeEntry(ext: "sh", baseName: "script", displayName: "New Shell Script", enabled: false, isBuiltIn: true, categoryID: dev.id),
            FileTypeEntry(ext: "html", baseName: "index", displayName: "New HTML", enabled: false, isBuiltIn: true, categoryID: allDisabled.id),
        ]

        let grouping = FileTypeMenuGrouping.build(entries: entries, categories: [dev, empty, allDisabled])

        XCTAssertTrue(grouping.topLevel.isEmpty)
        XCTAssertEqual(grouping.sections.map(\.title), ["dev"])
        XCTAssertEqual(grouping.sections[0].entries.map(\.ext), ["json"])
    }

    func testMenuGrouping_blankNameAndOrphanedCategoriesFallBackToTopLevel() {
        let blank = FileTypeCategory(name: "   ")
        let orphanedID = UUID()

        let entries = [
            FileTypeEntry(ext: "json", baseName: "data", displayName: "New JSON", enabled: true, isBuiltIn: true, categoryID: blank.id),
            FileTypeEntry(ext: "yml", baseName: "config", displayName: "New YAML", enabled: true, isBuiltIn: true, categoryID: orphanedID),
        ]

        let grouping = FileTypeMenuGrouping.build(entries: entries, categories: [blank])

        XCTAssertEqual(grouping.topLevel.map(\.ext), ["json", "yml"])
        XCTAssertTrue(grouping.sections.isEmpty)
    }
}
