import Foundation

enum FilenameGenerator {
    /// Returns a non-colliding file URL inside `directory`.
    /// - If `baseName` is non-empty: `"<baseName>.<ext>"`, `"<baseName> 2.<ext>"`, …
    /// - If `baseName` is empty:     `".<ext>"`,           `".<ext> 2"`,           …
    /// `fileExists` is injected for testability (defaults to FileManager).
    static func uniqueFileURL(
        in directory: URL,
        baseName: String,
        ext: String,
        fileExists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }
    ) -> URL {
        func candidate(_ i: Int) -> URL {
            directory.appendingPathComponent(filename(baseName: baseName, ext: ext, index: i))
        }

        var i = 1
        while fileExists(candidate(i)) { i += 1 }
        return candidate(i)
    }

    /// The `index`-th filename candidate (1 = no number). The single naming
    /// rule: both file creation and the Settings preview go through it.
    static func filename(baseName: String, ext: String, index: Int = 1) -> String {
        // Users sometimes type the full filename ("data.json", ".env") into the
        // base-name field; strip one redundant ".<ext>" suffix so the result
        // never doubles the extension (.env.env, data.json.json).
        var base = baseName
        let redundantSuffix = ".\(ext)"
        if base.lowercased().hasSuffix(redundantSuffix.lowercased()) {
            base = String(base.dropLast(redundantSuffix.count))
        }
        if base.isEmpty {
            return index == 1 ? ".\(ext)" : ".\(ext) \(index)"
        }
        return index == 1 ? "\(base).\(ext)" : "\(base) \(index).\(ext)"
    }

    struct Preview: Equatable {
        let filename: String
        /// Starts with a dot, so Finder hides it by default.
        let isHidden: Bool
    }

    /// The first file Finder would create for these field values, assuming no
    /// file of that name exists yet. `nil` when the fields cannot produce a
    /// file: an invalid extension, or a filename containing a path separator.
    static func preview(baseName: String, ext: String) -> Preview? {
        guard let validExt = try? FileTypeEntry.validateExtension(ext) else { return nil }
        let name = filename(baseName: baseName, ext: validExt)
        guard !name.contains("/") else { return nil }
        return Preview(filename: name, isHidden: name.hasPrefix("."))
    }
}
