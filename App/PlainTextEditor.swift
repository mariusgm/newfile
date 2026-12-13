import AppKit
import SwiftUI

/// The template editor's text surface: a plain `NSTextView` that keeps typed
/// characters literal, offers the native find bar (with Replace), and has its
/// own undo history.
///
/// SwiftUI's `TextEditor` exposes none of this on macOS 13. On 0.2.5 it turned
/// typed `"` into curly quotes and `...` into an ellipsis, and ⌘F did nothing
/// (baseline walkthrough in docs/specs/2026-11-16-template-editor-basics-design.md).
struct PlainTextEditor: NSViewRepresentable {
    @Binding var text: String
    let controller: PlainTextEditorController
    let accessibilityLabel: String
    /// Escape with the find bar closed (same as the sheet's Cancel).
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> FindBarScrollView {
        let scrollView = FindBarScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .textBackgroundColor

        let textView = PlainTextView.makeLiteral()
        textView.string = text
        textView.delegate = context.coordinator
        textView.textStorage?.delegate = context.coordinator
        textView.onCancel = onCancel
        textView.setAccessibilityLabel(accessibilityLabel)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                  height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        scrollView.documentView = textView

        controller.textView = textView
        scrollView.onFindBarVisibilityChange = { [weak controller] visible in
            controller?.isFindBarVisible = visible
        }

        // Caret at the end, nothing selected. Next run-loop turn: the view
        // has no window yet while SwiftUI builds the sheet.
        DispatchQueue.main.async {
            textView.window?.makeFirstResponder(textView)
            textView.moveCaretToEnd()
        }
        return scrollView
    }

    func updateNSView(_ scrollView: FindBarScrollView, context: Context) {
        context.coordinator.text = $text
        guard let textView = scrollView.documentView as? PlainTextView else { return }
        textView.onCancel = onCancel
        // Only an outside change is copied in. Resetting the string on every
        // update would drop the selection, IME composition and undo history.
        if textView.string != text, !textView.hasMarkedText() {
            textView.string = text
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
        var text: Binding<String>
        /// One history per editing session, so undo never reaches another
        /// type's template or the Settings window's fields.
        let undoManager = UndoManager()

        init(text: Binding<String>) { self.text = text }

        /// Every change to the characters, from typing, paste, undo/redo or
        /// Replace All. `textDidChange` alone missed undo, which would have
        /// left the saved buffer holding the undone text.
        func textStorage(_ textStorage: NSTextStorage,
                         didProcessEditing editedMask: NSTextStorageEditActions,
                         range editedRange: NSRange,
                         changeInLength delta: Int) {
            guard editedMask.contains(.editedCharacters) else { return }
            let current = textStorage.string
            if text.wrappedValue != current { text.wrappedValue = current }
        }

        func undoManager(for view: NSTextView) -> UndoManager? { undoManager }
    }
}

/// Find-bar state and the Find… command, shared by the sheet and the editor.
final class PlainTextEditorController: ObservableObject {
    @Published var isFindBarVisible = false
    weak var textView: PlainTextView?

    func showFind() {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        textView.performFinderAction(.showFindInterface)
    }
}

final class PlainTextView: NSTextView {
    var onCancel: (() -> Void)?

    /// A text view that stores exactly what is typed or pasted. Each automatic
    /// change is switched off on this view only; system settings are untouched.
    static func makeLiteral() -> PlainTextView {
        let textView = PlainTextView(frame: .zero)
        textView.isRichText = false
        textView.importsGraphics = false
        textView.usesFontPanel = false
        textView.usesRuler = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.smartInsertDeleteEnabled = false
        if #available(macOS 14.0, *) {
            // Tab accepts an inline prediction; in a template Tab is a tab.
            textView.inlinePredictionType = .no
        }
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.allowsUndo = true
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.textColor = .textColor
        textView.backgroundColor = .textBackgroundColor
        textView.drawsBackground = true
        textView.textContainerInset = NSSize(width: 4, height: 6)
        return textView
    }

    var isFindBarVisible: Bool { enclosingScrollView?.isFindBarVisible ?? false }

    func performFinderAction(_ action: NSTextFinder.Action) {
        let sender = NSMenuItem()
        sender.tag = action.rawValue
        performTextFinderAction(sender)
    }

    func moveCaretToEnd() {
        let end = (string as NSString).length
        setSelectedRange(NSRange(location: end, length: 0))
        scrollRangeToVisible(NSRange(location: end, length: 0))
    }

    /// Escape closes an open find bar first; with it closed, Escape cancels.
    override func cancelOperation(_ sender: Any?) {
        if isFindBarVisible {
            hideFindBar()
        } else {
            onCancel?()
        }
    }

    func hideFindBar() {
        performFinderAction(.hideFindInterface)
        window?.makeFirstResponder(self)
    }
}

/// Reports find-bar visibility, which the sheet needs to keep Escape from
/// reaching Cancel while the bar is open.
final class FindBarScrollView: NSScrollView {
    var onFindBarVisibilityChange: ((Bool) -> Void)?

    override var isFindBarVisible: Bool {
        didSet {
            if oldValue != isFindBarVisible { onFindBarVisibilityChange?(isFindBarVisible) }
        }
    }

    /// Escape in the find bar's own field reaches here, not the text view.
    override func cancelOperation(_ sender: Any?) {
        if isFindBarVisible, let textView = documentView as? PlainTextView {
            textView.hideFindBar()
        } else {
            super.cancelOperation(sender)
        }
    }
}
