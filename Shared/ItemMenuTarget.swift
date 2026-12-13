import Foundation

/// Where a file created from a right-click on Finder items (`.contextualMenuForItems`) lands (issue #31).
///
/// Rule: **beside the clicked items**, in the folder the Finder window shows, never inside a clicked
/// folder. It does the same as a right-click on that window's background. When the folder can't be
/// determined unambiguously, the answer is `nil` and the extension shows no rows (the behaviour up to
/// 0.2.5), never a guess.
///
/// Rows are offered only when Finder's own report proves the folder: `targetedURL` (the window's
/// folder, as measured on macOS 26.5.1 in #31) **equals** the common parent of `selectedItemURLs`.
/// Everything else returns `nil`:
/// - items from more than one folder (Search results, Recents);
/// - no `targetedURL` (views with no real folder);
/// - a `targetedURL` that isn't the items' parent: a search scope, a row inside an expanded list-view
///   subfolder, a column-view folder other than the one shown, **or `targetedURL` being the clicked
///   item itself**. Older macOS is described as reporting that last shape; there the window's folder
///   can't be confirmed (an item in an expanded subfolder looks the same), so it gets no rows, as in
///   0.2.5, rather than a guess;
/// - a parent that isn't an existing folder.
enum ItemMenuTarget {

    static func directory(
        target: URL?,
        selected: [URL],
        isDirectory: (URL) -> Bool = ItemMenuTarget.isExistingDirectory
    ) -> URL? {
        guard let target, !selected.isEmpty else { return nil }

        let parents = Set(selected.map { key($0.deletingLastPathComponent()) })
        guard parents.count == 1, let first = selected.first else { return nil }
        let parent = first.deletingLastPathComponent()

        guard key(target) == key(parent) else { return nil }

        guard isDirectory(parent) else { return nil }
        return parent
    }

    static func isExistingDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    /// Path-level identity: `/a/b` and `/a/b/` (a directory URL) are the same folder.
    private static func key(_ url: URL) -> String {
        url.standardizedFileURL.path
    }
}
