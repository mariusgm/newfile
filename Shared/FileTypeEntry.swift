import Foundation

struct FileTypeEntry: Codable, Identifiable, Equatable, Hashable {
    var id: UUID
    var ext: String
    var baseName: String
    // Absent in legacy stores. Even a name matching an English preset may be user input.
    private var usesPresetLabel: Bool?
    var displayName: String {
        didSet { usesPresetLabel = nil }
    }
    var template: String
    var enabled: Bool
    var isBuiltIn: Bool

    init(
        id: UUID = UUID(),
        ext: String,
        baseName: String,
        displayName: String,
        template: String = "",
        enabled: Bool = false,
        isBuiltIn: Bool = false,
        usesPresetLabel: Bool? = nil
    ) {
        self.id = id
        self.ext = ext
        self.baseName = baseName
        self.displayName = displayName
        self.template = template
        self.enabled = enabled
        self.isBuiltIn = isBuiltIn
        self.usesPresetLabel = usesPresetLabel
    }

    /// Menu label shown in Finder. Falls back to a label derived from the
    /// extension when `displayName` is blank (custom types created before the
    /// label was editable, or deliberately left empty).
    var menuTitle: String {
        menuTitle(in: L10n.bundle)
    }

    // Show the localized default as a prompt, so editing never saves a translation.
    var editableDisplayName: String {
        get { usesPresetLabel == true ? "" : displayName }
        set {
            // SwiftUI may write the empty prompt value back when a field gains focus.
            guard newValue != editableDisplayName else { return }
            displayName = newValue
        }
    }

    func menuTitle(in bundle: Bundle) -> String {
        let trimmed = editableDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? defaultMenuTitle(in: bundle) : trimmed
    }

    func defaultMenuTitle(in bundle: Bundle = L10n.bundle) -> String {
        if usesPresetLabel == true {
            return L10n.text(displayName, in: bundle)
        }
        return Self.derivedDisplayName(ext: ext, in: bundle)
    }

    static func derivedDisplayName(ext: String, in bundle: Bundle = L10n.bundle) -> String {
        let e = ext.trimmingCharacters(in: .whitespacesAndNewlines)
        return e.isEmpty ? L10n.text("New file", in: bundle)
            : L10n.format("New .%@", e, in: bundle)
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
