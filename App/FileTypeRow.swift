import SwiftUI

struct FileTypeRow: View {
    @Binding var entry: FileTypeEntry
    let onDelete: (() -> Void)?
    /// Supplied by the container; attaches drag-reorder to the handle only,
    /// so drags inside text fields never start a row move.
    let onReorderDrag: (() -> NSItemProvider)?
    /// Set while this row's extension field is invalid and Finder keeps using
    /// the last saved version; names that saved extension.
    var heldSavedExt: String? = nil

    @State private var showTemplateEditor = false
    @FocusState private var extFocused: Bool
    @FocusState private var baseNameFocused: Bool

    static let handleColumnWidth: CGFloat = 20
    static let toggleColumnWidth: CGFloat = 20
    static let iconColumnWidth: CGFloat = 36
    static let templateColumnWidth: CGFloat = 56
    static let deleteColumnWidth: CGFloat = 24

    /// Leading offset aligning secondary lines (error notice, filename preview)
    /// directly underneath the Extension column.
    private static let extensionLeadingInset: CGFloat =
        handleColumnWidth + 8 + toggleColumnWidth + 8 + iconColumnWidth + 8

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            fieldsRow
            if let extError {
                extErrorNotice(extError)
            } else if extFocused || baseNameFocused,
                      let preview = FilenameGenerator.preview(baseName: entry.baseName, ext: entry.ext) {
                filenamePreview(preview)
            }
        }
        .padding(.vertical, 4)
        .sheet(isPresented: $showTemplateEditor) {
            TemplateEditorSheet(extLabel: entry.ext, template: $entry.template)
        }
        .onAppear {
            // A just-added custom row (no extension yet) is ready to type into.
            // Set on the next run-loop turn: set during onAppear, the request
            // was dropped and focus fell to the window's first text field.
            if !entry.isBuiltIn && entry.ext.isEmpty {
                DispatchQueue.main.async { extFocused = true }
            }
        }
    }

    /// Shown for as long as the extension is invalid, whichever field has
    /// focus: what to fix, and what happens to the type until then. A red border
    /// on the field did this before, but the focus ring covered it, so the field
    /// turned red only after a click elsewhere.
    private func extErrorNotice(_ error: FileTypeEntry.ValidationError) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            // A row just added and still blank is unfinished, not wrong.
            if heldSavedExt != nil || !entry.ext.isEmpty {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
                    .accessibilityHidden(true)
            }
            (Text(errorMessage(error) + " ") + consequence)
                .foregroundStyle(.secondary)
        }
        .font(.caption)
        .padding(.leading, Self.extensionLeadingInset)
    }

    private var consequence: Text {
        guard let heldSavedExt else { return Text("Until then, this type isn't saved.") }
        return Text("Until then, Finder keeps using ")
            + Text(".\(heldSavedExt)").font(.system(.caption, design: .monospaced))
            + Text(".")
    }

    /// Secondary line, shown while the extension or filename field is being
    /// edited: the first file Finder would create from the current values.
    /// Same naming rule as the extension (FilenameGenerator.filename).
    private func filenamePreview(_ preview: FilenameGenerator.Preview) -> some View {
        (Text("Creates: ")
         + Text(preview.filename).font(.system(.caption, design: .monospaced))
         + Text(preview.isHidden ? " · hidden file" : ""))
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.leading, Self.extensionLeadingInset)
            .help("If a file with this name already exists, the new file gets a number.")
            .accessibilityLabel(preview.isHidden
                ? "Creates \(preview.filename), a hidden file"
                : "Creates \(preview.filename)")
    }

    private var fieldsRow: some View {
        HStack(spacing: 8) {
            dragHandle
                .frame(width: Self.handleColumnWidth)

            // Hidden visually; VoiceOver reads it.
            Toggle("Show \(entry.menuTitle) in the Finder menu", isOn: $entry.enabled)
                .labelsHidden()
                .frame(width: Self.toggleColumnWidth)
                .disabled(!extIsValid)
                .help(extIsValid ? "Show in the Finder menu"
                                 : "Enter a valid extension first")

            IconPickerButton(item: $entry, accessibilityItemLabel: entry.menuTitle)
                .frame(width: Self.iconColumnWidth)

            extensionField
                .frame(width: 110, alignment: .leading)

            TextField(
                "menu label",
                text: $entry.displayName,
                prompt: Text(FileTypeEntry.derivedDisplayName(ext: entry.ext))
            )
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: .infinity)
            .help("Label shown in the Finder menu")

            TextField(
                "filename",
                text: $entry.baseName,
                prompt: Text(entry.ext.isEmpty ? "filename" : ".\(entry.ext)")
            )
            .textFieldStyle(.roundedBorder)
            .focused($baseNameFocused)
            .frame(maxWidth: .infinity)
            .help("Filename for the created file. Blank creates a dotfile.")

            templateButton
                .frame(width: Self.templateColumnWidth)

            deleteColumn
                .padding(.leading, 4)
        }
    }

    @ViewBuilder
    private var dragHandle: some View {
        let handle = Image(systemName: "line.3.horizontal")
            .foregroundStyle(.tertiary)
            .help("Drag to reorder")
        if let onReorderDrag {
            handle.onDrag(onReorderDrag)
        } else {
            handle
        }
    }

    private var extIsValid: Bool { extError == nil }

    private var extError: FileTypeEntry.ValidationError? {
        guard !entry.isBuiltIn else { return nil }
        do {
            _ = try FileTypeEntry.validateExtension(entry.ext)
            return nil
        } catch {
            return error as? FileTypeEntry.ValidationError ?? .badCharacters
        }
    }

    private var templateButton: some View {
        Button(entry.template.isEmpty ? "Add…" : "Edit…") {
            showTemplateEditor = true
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint(entry.template.isEmpty ? nil : Color.accentColor)
        .help(entry.template.isEmpty ? "Add starter template" : "Edit starter template")
    }

    @ViewBuilder
    private var deleteColumn: some View {
        if let onDelete {
            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .frame(width: Self.deleteColumnWidth)
            .help("Delete this custom type")
        } else {
            // Built-ins can be disabled but not deleted; keep column alignment.
            Color.clear.frame(width: Self.deleteColumnWidth, height: 16)
        }
    }

    @ViewBuilder
    private var extensionField: some View {
        if entry.isBuiltIn {
            HStack(spacing: 1) {
                Text(".").foregroundStyle(.secondary)
                Text(entry.ext)
            }
            .font(.system(.body, design: .monospaced))
            .padding(.leading, 7)
        } else {
            HStack(spacing: 2) {
                Text(".")
                    .foregroundStyle(.secondary)
                    .font(.system(.body, design: .monospaced))
                TextField("ext", text: $entry.ext)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .focused($extFocused)
                    .onChange(of: entry.ext) { newValue in
                        normalize(newValue)
                    }
                    .help("File extension (letters, 0-9, . _ -)")
            }
        }
    }

    /// Drops a typed leading dot or spaces once the extension is valid.
    private func normalize(_ value: String) {
        if let normalized = try? FileTypeEntry.validateExtension(value), normalized != entry.ext {
            entry.ext = normalized
        }
    }

    private func errorMessage(_ error: FileTypeEntry.ValidationError) -> String {
        switch error {
        case .empty: return "Enter an extension."
        case .tooLong: return "Use at most 16 characters."
        case .badCharacters: return "Use only A–Z, 0–9, dots, dashes and underscores."
        }
    }
}
