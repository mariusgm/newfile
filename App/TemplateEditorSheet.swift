import SwiftUI

struct TemplateEditorSheet: View {
    let extLabel: String
    @Binding var template: String

    @State private var buffer: String
    private let hadTemplate: Bool
    @StateObject private var editor = PlainTextEditorController()
    @Environment(\.dismiss) private var dismiss

    init(extLabel: String, template: Binding<String>) {
        self.extLabel = extLabel
        self._template = template
        self._buffer = State(initialValue: template.wrappedValue)
        self.hadTemplate = !template.wrappedValue.isEmpty
    }

    private var title: String {
        extLabel.isEmpty ? L10n.text("Template") : L10n.format("Template for .%@", extLabel)
    }

    private var trimmedBuffer: String {
        buffer.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Non-blocking hints only — an invalid template still saves.
    private var warning: String? {
        guard !trimmedBuffer.isEmpty else { return nil }
        switch extLabel {
        case "json":
            let ok = (try? JSONSerialization.jsonObject(
                with: Data(trimmedBuffer.utf8), options: [.fragmentsAllowed])) != nil
            return ok ? nil : L10n.text("Not valid JSON yet — you can still save.")
        case "sh":
            return trimmedBuffer.hasPrefix("#!")
                ? nil
                : L10n.text("Tip: shell scripts usually start with a shebang, e.g. #!/bin/sh")
        default:
            return nil
        }
    }

    private var helperText: String {
        if let warning { return warning }
        return extLabel.isEmpty
            ? L10n.text("The contents of every new file created with this type.")
            : L10n.format("The contents of every new .%@ file created with this type.", extLabel)
    }

    /// macOS quarantines every file a sandboxed extension creates, and a
    /// quarantined script can't be executed directly (README § Shell scripts).
    private static let scriptNote: LocalizedStringKey =
        "To run a new script, use `sh script.sh`. macOS blocks `./script.sh`. [Learn more](https://github.com/mariusgm/newfile#shell-scripts-macos-blocks-scriptsh)"

    private var cancelButton: some View {
        Button("Cancel", role: .cancel) { dismiss() }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                // Secondary: opens the native find bar, which has Replace.
                Button("Find…") { editor.showFind() }
                    .keyboardShortcut("f", modifiers: .command)
                    .controlSize(.small)
                    .help("Find and replace in this template")
            }
            PlainTextEditor(text: $buffer, controller: editor,
                            accessibilityLabel: title,
                            onCancel: { dismiss() })
                .frame(minHeight: 220)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(.separator, lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 4) {
                Text(helperText)
                    .foregroundStyle(warning == nil ? AnyShapeStyle(.secondary)
                                                    : AnyShapeStyle(Color.orange))
                if extLabel == "sh" {
                    Text(Self.scriptNote).foregroundStyle(.secondary)
                }
            }
            .font(.caption)
            HStack {
                if hadTemplate {
                    Button("Remove Template", role: .destructive) {
                        template = ""
                        dismiss()
                    }
                    .tint(.red)
                    .help("The type keeps working; new files start empty")
                }
                Spacer()
                // While the find bar is open, Escape closes the bar instead.
                if editor.isFindBarVisible {
                    cancelButton
                } else {
                    cancelButton.keyboardShortcut(.cancelAction)
                }
                Button("Save Template") {
                    // Saving empty content removes the template — an empty
                    // template is indistinguishable from none.
                    template = buffer
                    dismiss()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(trimmedBuffer.isEmpty && !hadTemplate)
            }
        }
        .padding(20)
        .frame(minWidth: 560, idealWidth: 560, maxWidth: .infinity,
               minHeight: 420, idealHeight: 420, maxHeight: .infinity)
    }
}
