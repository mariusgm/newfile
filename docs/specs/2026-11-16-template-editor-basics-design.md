# Template editor basics — next release after 0.2.5

Date: 2026-11-16
Status: implemented on `feat/0.2.6` 2026-12-05 (§ Implementation); checked in the running app by the operator 2026-12-09 (§ Candidate walkthrough).
Release: next version after released 0.2.5 (8), named 0.2.6 by the operator on 2026-11-21; no version bump or release date in this change.

## Decision and user task

A user editing starter content should be able to find and replace a repeated value without leaving NewFile, and type literal code without prose-oriented substitutions. Deliver native Find/Replace and explicitly configured plain-text editing in the existing template sheet. This is a bounded craft improvement to an existing feature, not a growth experiment.

Lowest-effort visible addition: native Find/Replace. Use the platform text system rather than writing search UI or introducing a code-editor package. Reliable literal input and undo are the foundation for that addition. Syntax highlighting was considered in the May 7 design and deferred; it remains deferred here because language grammars, themes and editing-state integration add more scope than this task needs.

## Evidence and limits

Inspected `App/TemplateEditorSheet.swift` at `bf62ce2`, after the 0.2.5 release:
- A SwiftUI `TextEditor` with a 12-point monospaced font occupies the sheet.
- The view declares no Find/Replace affordance or explicit text-substitution settings.
- Save Template copies the buffer as-is; Cancel discards it. Existing templates can be removed. JSON parsing and shell shebang hints do not prevent saving.
- The sheet already declares flexible dimensions, with a 560 × 420 minimum. A larger editor alone is not a new feature.

These are source observations. The absence of explicit configuration does not prove that build 8 corrupts quotes, lacks undo, or cannot expose native editing commands. Before implementation, walk the installed editor and record what already works. Preserve native behavior already present; do not claim a reproduced defect without that check.

### Baseline walkthrough: installed 0.2.5 (8), 2026-12-05

The release build (Developer ID, notarized) on macOS 27.2.1, run by hand in Settings → a type's template **Add…**
sheet, then cancelled. These are observations on one Mac with its system-wide text settings, not a claim about
every setup.

**Typed input** (typed by hand, copied with ⌘A ⌘C; characters read from the clipboard):

| Typed | Stored | Changed |
|---|---|---|
| `"hello"` | `“hello”` (U+201C, U+201D) | **yes**: smart quotes |
| `it's` | `it’s` (U+2019) | **yes**: smart apostrophe |
| `--` | `- -` (two U+002D with a space between) | no dash substitution seen; the space isn't in the typed text and its cause wasn't established |
| `...` | `…` (U+2026) | **yes** |
| `(c)` | `(c)` | no |
| `teh` | `teh` | no autocorrection |
| `x␣␣y` (two spaces) | `x. y` | **yes**: double-space → period |
| `next` after that period | `next` | no automatic capital |

**Commands and settings**
- ⌘Z undoes the typing step by step: **yes**. ⇧⌘Z redo: **not established** (the tester was unsure).
- ⌘F: **no find bar** in the sheet. Edit → Find submenu with an enabled Find…: **no** (as answered).
- Right-click → Substitutions, ticked: **Smart Copy/Paste, Smart Quotes, Smart Dashes, Text Replacement**; not ticked:
  Smart Links, Data Detectors. The menu also offers Writing Tools (Show Writing Tools, Proofread, Rewrite).
  Spelling and Grammar → Correct Spelling Automatically: not checked.
- Cancel: the row still says **Add…** (nothing saved).

**Reading for the scope above.** Literal plain-text input is a reproduced defect on 0.2.5. Smart quotes, the ellipsis and
double-space period changed the typed characters, so a JSON or `.env` template typed by hand is saved with characters
it didn't contain. Find/Replace is missing. Undo works and must keep working. Redo is unconfirmed, so check it on the
candidate rather than calling it a defect.

## User-visible scope

1. **Find and replace within the current template.** A small secondary `Find…` button near the editor title opens the native find bar. Command-F does the same when the sheet is active. The native bar exposes Replace; next/previous match use native commands. Search and replacement never reach other file types. No custom toolbar or search engine.
2. **Literal plain text.** Straight quotes stay straight; double hyphens stay double hyphens. Disable automatic quote/dash substitution, automatic spelling correction and automatic text replacement for this editor. Paste imports text without rich-text attributes or attachments. No automatic indentation, reformatting, or whitespace trimming on save. Existing soft wrapping remains presentation-only.
3. **Standard editing.** Cut/copy/paste/select-all and Command-Z / Shift-Command-Z work. Find does not edit the document. Replacement participates in undo. Opening another template starts its own editing session; undo cannot reach another type's content.
4. **Focus and dismissal.** Opening the template sheet places the caret at the end without selecting existing content. This does not change the Settings window's no-field-focused behavior. Command-F focuses search. Escape closes an open find bar first; a subsequent Escape uses the existing Cancel behavior. Command-S saves and dismisses as today.
5. **Keep the current content contract.** Save commits the exact buffer; Cancel commits nothing; Remove Template clears only that type. Preserve the existing empty/whitespace-only behavior and nonblocking JSON/shell hints. The main Settings window remains a singleton.

The editor remains the main visual element; Save Template is the primary action. Find is secondary and replacement controls appear only when requested. Keep the existing sheet title, spacing and system colors. Keyboard and VoiceOver users must be able to reach and identify the editor, search, replacement and action controls. Verify light/dark appearances. Design follows the repository's native-app-design guidance: clear primary action and progressive disclosure.

## Smallest implementation

First check the installed app and supported SDK for existing native functionality. If the SwiftUI editor can meet the entire contract with supported public configuration, retain it. Otherwise replace only the editing surface with a small `NSViewRepresentable` hosting an `NSScrollView` and plain `NSTextView`; retain the SwiftUI sheet and its buffer/save semantics.

Use AppKit's `NSTextFinder`/find bar (`usesFindBar`) and native responder actions, with undo enabled. Route commands to the active editor; do not add app-global shortcuts that steal input from Settings or a different sheet. Explicitly configure substitution behavior per editor, never change system preferences. Keep selection, marked text/IME composition and undo history intact across SwiftUI updates: do not reset the text view's string on every update. No settings migration, new persisted preferences, third-party dependency or release artifact change is needed.

Apple references, checked 2026-11-16:
- [NSTextView](https://developer.apple.com/documentation/AppKit/NSTextView)
- [Native find bar](https://developer.apple.com/documentation/appkit/nstextview/usesfindbar)
- [Automatic quote substitution](https://developer.apple.com/documentation/appkit/nstextview/isautomaticquotesubstitutionenabled)
- [Undo support](https://developer.apple.com/documentation/appkit/nstextview/allowsundo)

Target remains macOS 13 and later. Verify public APIs against that deployment target. No reliance on private view introspection.

## Acceptance and shortest verification path

Record the baseline first, then test the changed sheet on a local candidate. Add focused regression coverage for buffer synchronization, Cancel isolation and undo only where the chosen implementation creates those failure modes; do not count source-string assertions as interaction tests.

- Load a multiline template with repeated `PROJECT_NAME`. Find via button and Command-F; move between matches; replace one and all; undo and redo. A missing query shows the native no-match state without changing content.
- Type ASCII quotes, apostrophes, `--`, indentation and a trailing newline. Paste formatted source text. Save, reopen, and create a file through the actual Finder extension: its UTF-8 content equals the intended plain-text buffer, including whitespace.
- Edit and replace, then Cancel: reopen to the original content. Save changes only the selected type. Remove Template retains its existing behavior.
- Open a second file type: no prior buffer or undo history leaks. Cursor and composed text do not jump or disappear while editing. Check a non-ASCII/IME input path.
- Verify sheet focus, Escape ordering and Command-S; opening Settings itself still selects no field. Find does not open another Settings window.
- Check an empty template, existing whitespace-only template, long line, and multiline template; no clipping or forced horizontal growth. Existing JSON and shell hints still allow saving.
- Verify keyboard navigation and accessibility labels, light/dark mode, deployment-target compatibility, and the supported current macOS version. State any older-OS runtime check not performed.

Done means the feature passes these interaction checks and the repository's applicable build/tests. Signing, update delivery and release publication use the existing release runbook separately. This spec does not authorize a release or alter the installed 0.2.5 app.

## Implementation (2026-12-05)

`App/PlainTextEditor.swift` replaces the `TextEditor` with an `NSViewRepresentable` around a plain `NSTextView` in an `NSScrollView`; the sheet, its buffer and Save/Cancel/Remove are unchanged.
- **Literal input:** on this view only, quote, dash, text-replacement, spelling-correction, completion, link and data-detection substitutions and smart insert/delete are off, plus inline prediction on macOS 14+ (Tab accepts a prediction there). Not rich text, no graphics. A unit test types `"hello"`, `it's`, `--` and `...` through `insertText` and gets them back unchanged; its control, the same view with quote and dash substitution on, changes the same input.
- **Double-space period is not covered by a per-view switch.** AppKit exposes it only as a read-only system setting (`NSSpellChecker.isAutomaticPeriodSubstitutionEnabled`), and it didn't occur in-process even with every substitution on, so neither the fix nor the defect could be reproduced there. Check it on the candidate.
- **Find/Replace:** `usesFindBar`; the small **Find…** button and ⌘F (a key equivalent on the sheet's own button, not app-wide) open it. Replace is the bar's own checkbox.
- **Undo/redo:** `allowsUndo`, with an `UndoManager` per editing session (delegate `undoManager(for:)`), so undo can't reach another type or the Settings fields. The buffer follows the text storage, not `textDidChange`: a unit test found that undo through the responder chain changed the text view but not the buffer, which Save would then have stored.
- **Escape:** the Cancel button keeps its Escape shortcut only while the find bar is closed. With the bar open, Escape from the editor or the bar's field closes the bar; the next Escape cancels.
- **Focus:** the caret goes to the end with nothing selected when the sheet opens.
- Tests: `Tests/PlainTextEditorTests.swift` (7), with the file added to the test target. Rendered light and dark, with the find bar open, in a scratch harness. Not yet exercised: real keyboard input, IME, VoiceOver, macOS 13–15.

## Candidate walkthrough (2026-12-09)

A Developer ID-signed, unnotarized build of the editor commit (0.2.6, build 8.1), installed in `/Applications` on one Mac, macOS 27.2.1. The operator passed all seven steps:
- Settings opens with no field selected. A saved custom type and its template survive a cleared extension. The filename preview is right for `.R`, `.env` and a blank name.
- Template editor: `"hi" a--b ...` and a double space stay as typed, with no added period. This settles the open double-space question above for this Mac; why it no longer happens wasn't investigated.
- Replace All works from the find bar and ⌘Z reverses it. A saved template matches the file Finder creates.
- Right-click on a file, a folder and both together shows the items and the file lands beside them. Toolbar and sidebar menus are unchanged.

In a scratch app around the real sheet, in-process key events also passed: ⌘F, Escape closing the bar and then cancelling without saving, ⌘S, undo and redo, formatted paste arriving plain, a fresh undo history on reopen, and accent composition.

Found during the walkthrough and fixed after that build: the setup window's toolbar step didn't say it happens in Finder. Not covered: the held-extension caption (not asked for separately), VoiceOver, IMEs beyond accent composition, macOS 13–15.

## Cut from this release scope

Syntax highlighting, line-number gutter, font/size controls, wrap toggle, auto-indent, completion, bracket matching, rich-text formatting, template variables, multiple named templates, import/export, external editor integration, previews and formatters. Revisit these only for a named editing task; they are not implied follow-on work.
