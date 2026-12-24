import Foundation

struct FileTypeEntry: Codable, Identifiable, Equatable, Hashable {
    var id: UUID
    var ext: String
    var baseName: String
    var displayName: String
    var template: String
    var enabled: Bool
    var isBuiltIn: Bool
    var categoryID: UUID?

    init(
        id: UUID = UUID(),
        ext: String,
        baseName: String,
        displayName: String,
        template: String = "",
        enabled: Bool = false,
        isBuiltIn: Bool = false,
        categoryID: UUID? = nil
    ) {
        self.id = id
        self.ext = ext
        self.baseName = baseName
        self.displayName = displayName
        self.template = template
        self.enabled = enabled
        self.isBuiltIn = isBuiltIn
        self.categoryID = categoryID
    }

    /// Menu label shown in Finder. Falls back to a label derived from the
    /// extension when `displayName` is blank (custom types created before the
    /// label was editable, or deliberately left empty).
    var menuTitle: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Self.derivedDisplayName(ext: ext) : trimmed
    }

    /// Default menu label for a type with no explicit displayName.
    static func derivedDisplayName(ext: String) -> String {
        let e = ext.trimmingCharacters(in: .whitespacesAndNewlines)
        return e.isEmpty ? "New file" : "New .\(e)"
    }

    enum ValidationError: Error, Equatable {
        case empty
        case tooLong
        case badCharacters
    }

    /// Normalizes (trim, drop leading dot) and validates a user-typed extension.
    /// Allowed: `[A-Za-z0-9._-]+`, max 16 characters, non-empty after normalization.
    /// Case is kept as typed: some formats use uppercase by convention
    /// (`.R`, `.Rproj`; issue #7).
    static func validateExtension(_ raw: String) throws -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasPrefix(".") { s.removeFirst() }
        if s.isEmpty { throw ValidationError.empty }
        if s.count > 16 { throw ValidationError.tooLong }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        if s.unicodeScalars.contains(where: { !allowed.contains($0) }) {
            throw ValidationError.badCharacters
        }
        return s
    }
}

/// User-defined submenu folder used to group file types when
/// "Group enabled types in a submenu" is enabled.
struct FileTypeCategory: Codable, Identifiable, Equatable, Hashable {
    var id: UUID
    var name: String

    init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }

    /// Trimmed title shown in the Finder submenu, or nil if blank.
    var menuTitle: String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// Pure grouping helper that maps enabled file types + ordered categories into
/// the top-level items and nested category submenus shown in Finder.
struct FileTypeMenuGrouping: Equatable {
    struct CategorySection: Equatable {
        let category: FileTypeCategory
        let title: String
        let entries: [FileTypeEntry]
    }

    let topLevel: [FileTypeEntry]
    let sections: [CategorySection]

    /// Groups `entries` (assumed already filtered to enabled, or filters defensively)
    /// into top-level rows and non-empty category sections.
    ///
    /// Categories with a blank name or zero enabled types are omitted; enabled types
    /// referencing a missing or blank-named category fall back to `topLevel` so an
    /// enabled type never vanishes from the Finder menu.
    static func build(
        entries: [FileTypeEntry],
        categories: [FileTypeCategory]
    ) -> FileTypeMenuGrouping {
        let enabledEntries = entries.filter { $0.enabled }
        let namedCategories: [(category: FileTypeCategory, title: String)] = categories.compactMap { cat in
            guard let title = cat.menuTitle else { return nil }
            return (cat, title)
        }
        let validIDs = Set(namedCategories.map { $0.category.id })

        let topLevel = enabledEntries.filter { entry in
            guard let cid = entry.categoryID else { return true }
            return !validIDs.contains(cid)
        }

        let sections: [CategorySection] = namedCategories.compactMap { item in
            let members = enabledEntries.filter { $0.categoryID == item.category.id }
            guard !members.isEmpty else { return nil }
            return CategorySection(category: item.category, title: item.title, entries: members)
        }

        return FileTypeMenuGrouping(topLevel: topLevel, sections: sections)
    }
}
