import AppKit
import SwiftUI
import XCTest

/// The template editor's text view, driven in a window inside the test
/// process. Typing goes through `insertText`, the path AppKit's automatic
/// quote and dash substitution runs on; each literal check has a control
/// that shows the same input does change with the substitutions on.
final class PlainTextEditorTests: XCTestCase {
    private var window: NSWindow!

    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300),
                          styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
    }

    override func tearDown() {
        window.close()
        window = nil
        super.tearDown()
    }

    private static let typed = ["\"hello\"", " it", "'", "s", " a", "-", "-", "b ", ".", ".", "."]
    private static let literal = "\"hello\" it's a--b ..."

    private func spin() { RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }

    private func host(_ textView: NSTextView) -> NSScrollView {
        let scrollView = FindBarScrollView(frame: window.contentView!.bounds)
        textView.frame = scrollView.bounds
        scrollView.documentView = textView
        window.contentView!.addSubview(scrollView)
        window.makeFirstResponder(textView)
        return scrollView
    }

    private func type(_ pieces: [String], into textView: NSTextView) {
        for piece in pieces {
            textView.insertText(piece, replacementRange: textView.selectedRange())
            spin()
        }
    }

    func testTypedQuotesDashesAndDotsStayLiteral() {
        let textView = PlainTextView.makeLiteral()
        _ = host(textView)
        type(Self.typed, into: textView)
        XCTAssertEqual(textView.string, Self.literal)
    }

    func testControlSubstitutionsOnChangeTheSameInput() {
        let textView = PlainTextView.makeLiteral()
        textView.isAutomaticQuoteSubstitutionEnabled = true
        textView.isAutomaticDashSubstitutionEnabled = true
        _ = host(textView)
        type(Self.typed, into: textView)
        XCTAssertNotEqual(textView.string, Self.literal,
                          "the literal test proves nothing if this input is never substituted")
    }

    func testPlainTextOnlyAndNativeFindBar() {
        let textView = PlainTextView.makeLiteral()
        XCTAssertFalse(textView.isRichText)
        XCTAssertFalse(textView.importsGraphics)
        XCTAssertFalse(textView.isAutomaticTextReplacementEnabled)
        XCTAssertFalse(textView.isAutomaticSpellingCorrectionEnabled)
        XCTAssertFalse(textView.smartInsertDeleteEnabled)
        XCTAssertTrue(textView.usesFindBar)
        XCTAssertTrue(textView.allowsUndo)
    }

    func testEditsReachTheBindingAndUndoRedoUsesTheSessionHistory() {
        var stored = "start"
        let binding = Binding(get: { stored }, set: { stored = $0 })
        let coordinator = PlainTextEditor.Coordinator(text: binding)
        let textView = PlainTextView.makeLiteral()
        textView.string = stored
        textView.delegate = coordinator
        textView.textStorage?.delegate = coordinator
        _ = host(textView)
        textView.moveCaretToEnd()

        type([" more"], into: textView)
        XCTAssertEqual(stored, "start more")
        XCTAssertTrue(textView.undoManager === coordinator.undoManager)

        // Through the responder chain, as Edit → Undo / Redo send them.
        XCTAssertTrue(textView.tryToPerform(Selector(("undo:")), with: nil))
        spin()
        XCTAssertEqual(textView.string, "start")
        XCTAssertEqual(stored, "start")
        XCTAssertTrue(textView.tryToPerform(Selector(("redo:")), with: nil))
        spin()
        XCTAssertEqual(stored, "start more")
    }

    func testEachSessionHasItsOwnUndoHistory() {
        let a = PlainTextEditor.Coordinator(text: .constant(""))
        let b = PlainTextEditor.Coordinator(text: .constant(""))
        XCTAssertFalse(a.undoManager === b.undoManager)
    }

    func testEscapeClosesTheFindBarFirstThenCancels() {
        let textView = PlainTextView.makeLiteral()
        textView.string = "PROJECT_NAME and PROJECT_NAME"
        let scrollView = host(textView) as! FindBarScrollView
        var reported: [Bool] = []
        scrollView.onFindBarVisibilityChange = { reported.append($0) }
        var cancels = 0
        textView.onCancel = { cancels += 1 }

        textView.performFinderAction(.showFindInterface)
        spin()
        XCTAssertTrue(scrollView.isFindBarVisible)
        XCTAssertEqual(reported.last, true)

        textView.cancelOperation(nil)
        spin()
        XCTAssertFalse(scrollView.isFindBarVisible)
        XCTAssertEqual(reported.last, false)
        XCTAssertEqual(cancels, 0)
        XCTAssertEqual(textView.string, "PROJECT_NAME and PROJECT_NAME", "find must not edit")

        textView.cancelOperation(nil)
        XCTAssertEqual(cancels, 1)
    }

    func testCaretGoesToTheEndWithNothingSelected() {
        let textView = PlainTextView.makeLiteral()
        textView.string = "line one\nline two"
        _ = host(textView)
        textView.setSelectedRange(NSRange(location: 0, length: 4))
        textView.moveCaretToEnd()
        XCTAssertEqual(textView.selectedRange(), NSRange(location: 17, length: 0))
    }
}
