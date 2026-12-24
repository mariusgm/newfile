import SwiftUI

/// Compact button displaying the current (custom or inferred) SF Symbol for an
/// item. Clicking opens `IconPickerPopover` so the user can choose a custom
/// SF Symbol or reset back to automatic inference.
///
/// Works identically for file types and future categories via `IconSubject` /
/// `IconRepresentable`.
struct IconPickerButton: View {
    @Binding var iconName: String?
    let subject: IconSubject
    let accessibilityItemLabel: String

    @State private var isPresented = false

    init(
        iconName: Binding<String?>,
        subject: IconSubject,
        accessibilityItemLabel: String
    ) {
        self._iconName = iconName
        self.subject = subject
        self.accessibilityItemLabel = accessibilityItemLabel
    }

    init<Item: IconRepresentable>(
        item: Binding<Item>,
        accessibilityItemLabel: String
    ) {
        self._iconName = Binding(
            get: { item.wrappedValue.iconName },
            set: { item.wrappedValue.iconName = $0 }
        )
        self.subject = item.wrappedValue.iconSubject
        self.accessibilityItemLabel = accessibilityItemLabel
    }

    private var customSymbol: String? {
        IconResolver.normalizedCustomSymbol(iconName)
    }

    private var hasCustomIcon: Bool {
        customSymbol != nil
    }

    private var resolvedSymbol: String {
        IconResolver.resolveSymbol(custom: iconName, for: subject)
    }

    private var tooltipText: String {
        if hasCustomIcon {
            return "Custom icon (\(resolvedSymbol)). Click to change or reset to automatic."
        }
        return "Automatic icon (\(resolvedSymbol)). Click to choose a custom icon."
    }

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: resolvedSymbol)
                .font(.system(size: 13))
                .frame(width: 18, height: 16)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint(hasCustomIcon ? Color.accentColor : nil)
        .help(tooltipText)
        .accessibilityLabel("Icon for \(accessibilityItemLabel)")
        .accessibilityValue(hasCustomIcon ? "Custom, \(resolvedSymbol)" : "Automatic, \(resolvedSymbol)")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            IconPickerPopover(iconName: $iconName, subject: subject)
        }
    }
}

/// Popover for choosing an SF Symbol or resetting to automatic inference.
struct IconPickerPopover: View {
    @Binding var iconName: String?
    let subject: IconSubject

    @State private var query = ""
    @State private var hoveredSymbol: String?
    @Environment(\.dismiss) private var dismiss

    private static let columns = Array(
        repeating: GridItem(.fixed(42), spacing: 6),
        count: 6
    )

    private var customSymbol: String? {
        IconResolver.normalizedCustomSymbol(iconName)
    }

    private var inferredSymbol: String {
        IconResolver.inferredSymbol(for: subject)
    }

    private var filteredSections: [IconCatalog.Section] {
        IconCatalog.filteredSections(matching: query, for: subject)
    }

    private var exactCustomMatch: String? {
        IconCatalog.exactCustomSymbol(for: query)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            automaticRow

            searchField

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let exactCustomMatch {
                        customSymbolSection(exactCustomMatch)
                    }

                    if filteredSections.isEmpty && exactCustomMatch == nil {
                        emptyState
                    } else {
                        ForEach(filteredSections) { section in
                            sectionView(section)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(height: 250)
        }
        .padding(12)
        .frame(width: 312)
    }

    private var automaticRow: some View {
        let isAutomatic = customSymbol == nil
        return Button {
            iconName = nil
            dismiss()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: inferredSymbol)
                    .font(.system(size: 14))
                    .frame(width: 22, height: 22)
                    .foregroundStyle(isAutomatic ? Color.accentColor : .primary)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Automatic")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(inferredSymbol)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                if isAutomatic {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                } else {
                    Text("Reset")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isAutomatic ? Color.accentColor.opacity(0.12) : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(
                        isAutomatic ? Color.accentColor.opacity(0.5) : Color(nsColor: .separatorColor),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .help("Use the icon inferred automatically")
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .font(.caption)

            TextField("Search or SF Symbol name…", text: $query)
                .textFieldStyle(.plain)
                .font(.callout)

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        )
    }

    private func customSymbolSection(_ symbolName: String) -> some View {
        let isSelected = customSymbol == symbolName
        return VStack(alignment: .leading, spacing: 6) {
            Text("Custom SF Symbol")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Button {
                iconName = symbolName
                dismiss()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: symbolName)
                        .font(.system(size: 15))
                        .frame(width: 24, height: 24)
                    Text(symbolName)
                        .font(.system(.caption, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isSelected ? Color.accentColor.opacity(0.16) : Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(
                            isSelected ? Color.accentColor : Color(nsColor: .separatorColor),
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(.plain)
            .help("Use SF Symbol “\(symbolName)”")
        }
    }

    private func sectionView(_ section: IconCatalog.Section) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(section.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: Self.columns, spacing: 6) {
                ForEach(section.choices) { choice in
                    symbolTile(choice.symbolName)
                }
            }
        }
    }

    private func symbolTile(_ symbolName: String) -> some View {
        let isSelected = customSymbol == symbolName
        let isHovered = hoveredSymbol == symbolName
        return Button {
            iconName = symbolName
            dismiss()
        } label: {
            Image(systemName: symbolName)
                .font(.system(size: 15))
                .foregroundStyle(isSelected ? Color.accentColor : .primary)
                .frame(width: 42, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(tileBackground(isSelected: isSelected, isHovered: isHovered))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(
                            isSelected ? Color.accentColor : .clear,
                            lineWidth: 1.5
                        )
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredSymbol = hovering ? symbolName : (hoveredSymbol == symbolName ? nil : hoveredSymbol)
        }
        .help(symbolName)
        .accessibilityLabel(symbolName)
    }

    private func tileBackground(isSelected: Bool, isHovered: Bool) -> Color {
        if isSelected {
            return Color.accentColor.opacity(0.16)
        }
        if isHovered {
            return Color(nsColor: .selectedControlColor).opacity(0.25)
        }
        return Color(nsColor: .controlBackgroundColor).opacity(0.6)
    }

    private var emptyState: some View {
        VStack(spacing: 4) {
            Text("No matching symbols")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
            Text("Try a keyword like “code” or an exact SF Symbol name.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}

#Preview("File Type Icon Picker") {
    IconPickerPopover(
        iconName: .constant(nil),
        subject: .fileType(ext: "md")
    )
}

