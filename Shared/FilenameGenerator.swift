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
        var base = cleaned(baseName)
        let redundantSuffix = ".\(ext)"
        if base.lowercased().hasSuffix(redundantSuffix.lowercased()) {
            base = cleaned(String(base.dropLast(redundantSuffix.count)))
        }
        if base.isEmpty {
            return index == 1 ? ".\(ext)" : ".\(ext) \(index)"
        }
        return index == 1 ? "\(base).\(ext)" : "\(base) \(index).\(ext)"
    }

    /// What a typed default filename means as a name in the target folder.
    /// Applied here, not in Settings, so names saved earlier are covered too.
    /// - Spaces at the end are dropped ("Untitled " made "Untitled .md"); a
    ///   name of only spaces counts as blank. Leading spaces stay: some people
    ///   use them to sort a file first, and they are visible in the field.
    /// - "/" becomes "-". As a path separator it made creation fail, or put the
    ///   file in a subfolder or, with "../", in the parent folder.
    private static func cleaned(_ name: String) -> String {
        var s = name.replacingOccurrences(of: "/", with: "-")
        while let last = s.last, last.isWhitespace { s.removeLast() }
        return s
    }

    struct Preview: Equatable {
        let filename: String
        /// Starts with a dot, so Finder hides it by default.
        let isHidden: Bool
    }

    /// The first file Finder would create for these field values, assuming no
    /// file of that name exists yet. `nil` when the extension is invalid.
    static func preview(baseName: String, ext: String) -> Preview? {
        guard let validExt = try? FileTypeEntry.validateExtension(ext) else { return nil }
        let name = filename(baseName: baseName, ext: validExt)
        return Preview(filename: name, isHidden: name.hasPrefix("."))
    }
}
