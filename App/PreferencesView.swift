import Combine
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class PreferencesViewModel: ObservableObject {
    @Published var fileTypes: [FileTypeEntry]
    @Published var categories: [FileTypeCategory]
    @Published var useRightClickSubmenu: Bool {
        didSet { store?.useRightClickSubmenu = useRightClickSubmenu }
    }

    /// What the store holds now. A saved row whose extension is mid-edit is
    /// written from here, so an invalid field never deletes a saved type.
    @Published private(set) var lastSaved: [FileTypeEntry]

    private let store: SettingsStore?
    private var persistCancellable: AnyCancellable?

    init(store: SettingsStore? = SettingsStore.appGroupStore()) {
        self.store = store
        let initial = store?.fileTypes ?? SeedPresets.builtIns
        self.fileTypes = initial
        self.lastSaved = initial
        self.categories = store?.categories ?? []
        self.useRightClickSubmenu = store?.useRightClickSubmenu ?? false

        // Persist off a debounce, not per keystroke: every edit used to JSON-encode
        // the full list into UserDefaults synchronously from the row's onChange.
        let fileTypeChanges = $fileTypes.dropFirst().map { _ in () }
        let categoryChanges = $categories.dropFirst().map { _ in () }
        persistCancellable = Publishers.Merge(fileTypeChanges, categoryChanges)
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.persist() }
            }
    }

    /// Rows with an invalid extension stay visible in the UI but never reach
    /// the store as typed (the extension would render them in the Finder menu).
    /// A saved row keeps its last saved extension until the field is valid; a
    /// row that was never valid is left out.
    func persist() {
        let toSave = FileTypePersistence.entriesToSave(edited: fileTypes, lastSaved: lastSaved)
        store?.fileTypes = toSave
        store?.categories = categories
        lastSaved = toSave
    }

    func isHoldingLastSaved(_ entry: FileTypeEntry) -> Bool {
        FileTypePersistence.isHoldingLastSaved(entry, lastSaved: lastSaved)
    }

    /// The saved extension Finder still uses while this row's field is invalid.
    func heldSavedExt(for entry: FileTypeEntry) -> String? {
        guard isHoldingLastSaved(entry) else { return nil }
        return lastSaved.first { $0.id == entry.id }?.ext
    }

    func delete(_ entry: FileTypeEntry) {
        fileTypes.removeAll { $0.id == entry.id }
        persist()
    }

    func addCustomType() {
        let new = FileTypeEntry(
            ext: "",
            baseName: "",
            displayName: "",  // blank -> menuTitle derives from ext
            template: "",
            enabled: true,
            isBuiltIn: false
        )
        fileTypes.append(new)
    }

    // MARK: - Categories

    @discardableResult
    func addCategory() -> UUID {
        let category = FileTypeCategory(name: "")
        categories.append(category)
        persist()
        return category.id
    }

    /// Deletes a category and returns its member types to Top Level (never deletes types).
    func deleteCategory(_ category: FileTypeCategory) {
        for idx in fileTypes.indices where fileTypes[idx].categoryID == category.id {
            fileTypes[idx].categoryID = nil
        }
        categories.removeAll { $0.id == category.id }
        persist()
    }

    func assign(_ entryID: UUID, to categoryID: UUID?) {
        guard let idx = fileTypes.firstIndex(where: { $0.id == entryID }) else { return }
        fileTypes[idx].categoryID = categoryID
        persist()
    }

    /// Entries displayed under `categoryID` (`nil` = Top Level, including orphaned IDs).
    func entries(in categoryID: UUID?) -> [FileTypeEntry] {
        let validIDs = Set(categories.map(\.id))
        if let categoryID {
            return fileTypes.filter { $0.categoryID == categoryID }
        }
        return fileTypes.filter { entry in
            guard let cid = entry.categoryID else { return true }
            return !validIDs.contains(cid)
        }
    }

    func enabledCount(in categoryID: UUID) -> Int {
        fileTypes.reduce(0) { count, entry in
            count + ((entry.categoryID == categoryID && entry.enabled) ? 1 : 0)
        }
    }

    /// Moves a dragged file type over another row, updating its category when crossing sections.
    func moveEntry(draggedID: UUID, to targetID: UUID, inGroupedMode: Bool) {
        guard draggedID != targetID,
              let from = fileTypes.firstIndex(where: { $0.id == draggedID }),
              let to = fileTypes.firstIndex(where: { $0.id == targetID })
        else { return }

        if inGroupedMode {
            let validIDs = Set(categories.map(\.id))
            let targetCategory = fileTypes[to].categoryID.flatMap { validIDs.contains($0) ? $0 : nil }
            fileTypes[from].categoryID = targetCategory
        }

        withAnimation {
            fileTypes.move(fromOffsets: IndexSet(integer: from),
                           toOffset: to > from ? to + 1 : to)
        }
    }

    /// Moves a dragged file type into `categoryID` (or Top Level when `nil`),
    /// placing it at the end of that section's entries.
    func moveEntryToCategory(draggedID: UUID, categoryID: UUID?) {
        guard let from = fileTypes.firstIndex(where: { $0.id == draggedID }) else { return }
        let validIDs = Set(categories.map(\.id))
        let normalizedTarget = categoryID.flatMap { validIDs.contains($0) ? $0 : nil }

        withAnimation {
            fileTypes[from].categoryID = normalizedTarget
            if let lastInSection = fileTypes.lastIndex(where: { entry in
                guard entry.id != draggedID else { return false }
                if let normalizedTarget {
                    return entry.categoryID == normalizedTarget
                }
                return entry.categoryID == nil || !validIDs.contains(entry.categoryID!)
            }) {
                let destination = lastInSection + 1
                if destination != from && destination != from + 1 {
                    fileTypes.move(fromOffsets: IndexSet(integer: from), toOffset: destination)
                }
            }
        }
        persist()
    }

    func moveCategory(draggedID: UUID, to targetID: UUID) {
        guard draggedID != targetID,
              let from = categories.firstIndex(where: { $0.id == draggedID }),
              let to = categories.firstIndex(where: { $0.id == targetID })
        else { return }
        withAnimation {
            categories.move(fromOffsets: IndexSet(integer: from),
                            toOffset: to > from ? to + 1 : to)
        }
    }
}

private enum DragPayload: Equatable {
    case entry(UUID)
    case category(UUID)
}

private enum CategoryDropHighlight: Equatable {
    case topLevel
    case category(UUID)
}

struct PreferencesView: View {
    /// Owned by PreferencesWindowController for the life of one open window.
    @ObservedObject var vm: PreferencesViewModel
    let onDone: () -> Void

    @State private var dragging: DragPayload?
    @State private var dropHighlight: CategoryDropHighlight?
    @State private var collapsedCategoryIDs: Set<UUID> = []
    @State private var newlyAddedCategoryID: UUID?

    private var showsCategories: Bool {
        vm.useRightClickSubmenu && !vm.categories.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text("File Types").font(.headline)
                Spacer()
                Button("+ Add Category") {
                    let id = vm.addCategory()
                    collapsedCategoryIDs.remove(id)
                    newlyAddedCategoryID = id
                }
                .disabled(!vm.useRightClickSubmenu)
                .help(vm.useRightClickSubmenu
                      ? "Add a category submenu for grouping file types"
                      : "Enable \"Group enabled types in a submenu\" to use categories")
                Button("+ Add Type…") { vm.addCustomType() }
            }

            columnHeaders

            // Plain ScrollView, not List: the NSTableView row machinery behind
            // List added first-click latency on the row text fields.
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(spacing: 0) {
                        if showsCategories {
                            groupedContent
                        } else {
                            flatContent
                        }
                    }
                    .padding(.vertical, 8)
                }
                .onChange(of: newlyAddedCategoryID) { _, newID in
                    guard let newID else { return }
                    withAnimation {
                        scrollProxy.scrollTo(newID, anchor: .bottom)
                    }
                }
            }
            .frame(minHeight: 320, maxHeight: .infinity)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            )

            Toggle("Group enabled types in a submenu", isOn: $vm.useRightClickSubmenu)
            Text(submenuHelperText)
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Spacer()
                Button("Done") {
                    vm.persist()
                    onDone()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(minWidth: 660, minHeight: 560)
        .background(InitialFocusClearer())
    }

    private var submenuHelperText: String {
        if vm.useRightClickSubmenu {
            return "Enabled types appear in a New File submenu. Add categories to group them into nested submenus."
        } else if !vm.categories.isEmpty {
            return "When off, each enabled type appears directly in the Finder menu and categories are inactive."
        } else {
            return "When off, each enabled type appears directly in the Finder menu."
        }
    }

    // MARK: - Flat Content (submenu OFF or no categories yet)

    @ViewBuilder
    private var flatContent: some View {
        ForEach($vm.fileTypes) { $entry in
            if !entry.isBuiltIn && isFirstCustom(entry, in: vm.fileTypes) {
                sectionHeader("Custom Types")
            }
            FileTypeRow(
                entry: $entry,
                onDelete: entry.isBuiltIn ? nil : { vm.delete(entry) },
                onReorderDrag: {
                    dragging = .entry(entry.id)
                    return NSItemProvider(object: entry.id.uuidString as NSString)
                },
                heldSavedExt: vm.heldSavedExt(for: entry)
            )
            .padding(.horizontal, 8)
            .onDrop(of: [.text],
                    delegate: RowReorderDelegate(
                        targetID: entry.id,
                        vm: vm,
                        inGroupedMode: false,
                        dragging: $dragging,
                        dropHighlight: $dropHighlight
                    ))
        }
    }

    // MARK: - Grouped Content (submenu ON with categories)

    @ViewBuilder
    private var groupedContent: some View {
        let topLevelEntries = vm.entries(in: nil)

        topLevelHeader(count: topLevelEntries.count)

        if topLevelEntries.isEmpty {
            emptyDropZone(
                text: "No top-level types — drag a type here to show it directly in the New File submenu.",
                highlight: .topLevel,
                categoryID: nil
            )
        } else {
            ForEach(topLevelEntries) { entry in
                if let binding = entryBinding(for: entry.id) {
                    groupedRow(entry: entry, binding: binding, insideCategory: false)
                }
            }
        }

        ForEach(vm.categories) { category in
            if let catBinding = categoryBinding(for: category.id) {
                let members = vm.entries(in: category.id)
                let isCollapsed = collapsedCategoryIDs.contains(category.id)

                VStack(spacing: 0) {
                    CategoryHeaderRow(
                        category: catBinding,
                        totalCount: members.count,
                        enabledCount: vm.enabledCount(in: category.id),
                        isCollapsed: isCollapsed,
                        isHighlighted: dropHighlight == .category(category.id),
                        shouldFocusName: newlyAddedCategoryID == category.id,
                        onDidFocusName: {
                            if newlyAddedCategoryID == category.id {
                                newlyAddedCategoryID = nil
                            }
                        },
                        onToggleCollapse: {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                if isCollapsed {
                                    collapsedCategoryIDs.remove(category.id)
                                } else {
                                    collapsedCategoryIDs.insert(category.id)
                                }
                            }
                        },
                        onDelete: {
                            collapsedCategoryIDs.remove(category.id)
                            vm.deleteCategory(category)
                        },
                        onReorderDrag: {
                            dragging = .category(category.id)
                            return NSItemProvider(object: category.id.uuidString as NSString)
                        }
                    )
                    .padding(.horizontal, 8)
                    .padding(.top, 10)
                    .padding(.bottom, 2)
                    .onDrop(of: [.text],
                            delegate: CategoryHeaderDropDelegate(
                                categoryID: category.id,
                                vm: vm,
                                dragging: $dragging,
                                dropHighlight: $dropHighlight,
                                collapsedCategoryIDs: $collapsedCategoryIDs
                            ))

                    if !isCollapsed {
                        if members.isEmpty {
                            emptyDropZone(
                                text: "Drag file types here or right-click a type to move it into this category.",
                                highlight: .category(category.id),
                                categoryID: category.id
                            )
                        } else {
                            ForEach(members) { entry in
                                if let binding = entryBinding(for: entry.id) {
                                    groupedRow(entry: entry, binding: binding, insideCategory: true)
                                }
                            }
                        }
                    }
                }
                .id(category.id)
            }
        }
    }

    @ViewBuilder
    private func groupedRow(
        entry: FileTypeEntry,
        binding: Binding<FileTypeEntry>,
        insideCategory: Bool
    ) -> some View {
        FileTypeRow(
            entry: binding,
            onDelete: entry.isBuiltIn ? nil : { vm.delete(entry) },
            onReorderDrag: {
                dragging = .entry(entry.id)
                return NSItemProvider(object: entry.id.uuidString as NSString)
            },
            heldSavedExt: vm.heldSavedExt(for: entry)
        )
        .padding(.horizontal, 8)
        .overlay(alignment: .leading) {
            if insideCategory {
                // Visual grouping cue without shifting columns out of alignment with columnHeaders.
                Rectangle()
                    .fill(Color.secondary.opacity(0.25))
                    .frame(width: 2)
                    .padding(.leading, 4)
                    .padding(.vertical, 2)
            }
        }
        .contextMenu {
            moveToCategoryMenu(for: entry)
        }
        .onDrop(of: [.text],
                delegate: RowReorderDelegate(
                    targetID: entry.id,
                    vm: vm,
                    inGroupedMode: true,
                    dragging: $dragging,
                    dropHighlight: $dropHighlight
                ))
    }

    @ViewBuilder
    private func moveToCategoryMenu(for entry: FileTypeEntry) -> some View {
        Menu("Move to Category") {
            Button {
                vm.assign(entry.id, to: nil)
            } label: {
                if entry.categoryID == nil {
                    Label("Top Level (None)", systemImage: "checkmark")
                } else {
                    Text("Top Level (None)")
                }
            }
            if !vm.categories.isEmpty {
                Divider()
                ForEach(vm.categories) { cat in
                    Button {
                        vm.assign(entry.id, to: cat.id)
                    } label: {
                        let label = cat.menuTitle ?? "Untitled Category"
                        if entry.categoryID == cat.id {
                            Label(label, systemImage: "checkmark")
                        } else {
                            Text(label)
                        }
                    }
                }
            }
        }
    }

    private func topLevelHeader(count: Int) -> some View {
        let isHighlighted = dropHighlight == .topLevel
        return HStack(spacing: 6) {
            Text("Top Level")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            if case .entry = dragging {
                Text("Drop here for top level")
                    .font(.caption2)
                    .foregroundStyle(isHighlighted ? Color.accentColor : .secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isHighlighted ? Color.accentColor.opacity(0.12) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isHighlighted ? Color.accentColor : Color.clear, lineWidth: 1.5)
        )
        .padding(.horizontal, 8)
        .padding(.bottom, 2)
        .onDrop(of: [.text],
                delegate: SectionDropDelegate(
                    categoryID: nil,
                    highlight: .topLevel,
                    vm: vm,
                    dragging: $dragging,
                    dropHighlight: $dropHighlight,
                    collapsedCategoryIDs: $collapsedCategoryIDs
                ))
    }

    private func emptyDropZone(
        text: String,
        highlight: CategoryDropHighlight,
        categoryID: UUID?
    ) -> some View {
        let isHighlighted = dropHighlight == highlight
        return Text(text)
            .font(.caption)
            .foregroundStyle(isHighlighted ? Color.accentColor : .secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isHighlighted ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.02))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(
                        isHighlighted ? Color.accentColor : Color(nsColor: .separatorColor).opacity(0.6),
                        style: StrokeStyle(lineWidth: isHighlighted ? 1.5 : 1, dash: [4, 3])
                    )
            )
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .onDrop(of: [.text],
                    delegate: SectionDropDelegate(
                        categoryID: categoryID,
                        highlight: highlight,
                        vm: vm,
                        dragging: $dragging,
                        dropHighlight: $dropHighlight,
                        collapsedCategoryIDs: $collapsedCategoryIDs
                    ))
    }

    // MARK: - Safe UUID Bindings

    private func entryBinding(for id: UUID) -> Binding<FileTypeEntry>? {
        guard let initial = vm.fileTypes.first(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { vm.fileTypes.first(where: { $0.id == id }) ?? initial },
            set: { updated in
                if let idx = vm.fileTypes.firstIndex(where: { $0.id == id }) {
                    vm.fileTypes[idx] = updated
                }
            }
        )
    }

    private func categoryBinding(for id: UUID) -> Binding<FileTypeCategory>? {
        guard let initial = vm.categories.first(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { vm.categories.first(where: { $0.id == id }) ?? initial },
            set: { updated in
                if let idx = vm.categories.firstIndex(where: { $0.id == id }) {
                    vm.categories[idx] = updated
                }
            }
        )
    }

    /// Column captions for the row fields. Mirrors FileTypeRow's fixed widths
    /// so the captions line up; "enabled" spans the handle + toggle columns.
    private var columnHeaders: some View {
        HStack(spacing: 8) {
            Text("Enabled")
                .frame(width: FileTypeRow.handleColumnWidth + 8 + FileTypeRow.toggleColumnWidth,
                       alignment: .trailing)
                .help("Checked types appear in the Finder menu")
            Text("Extension")
                .frame(width: 110, alignment: .leading)
            Text("Menu Label")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Default Filename")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Template")
                .frame(width: FileTypeRow.templateColumnWidth)
            Color.clear.frame(width: FileTypeRow.deleteColumnWidth + 4, height: 1)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.bottom, -6)
    }

    private func isFirstCustom(_ entry: FileTypeEntry, in list: [FileTypeEntry]) -> Bool {
        guard let first = list.first(where: { !$0.isBuiltIn }) else { return false }
        return first.id == entry.id
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 14)
            .padding(.bottom, 2)
            .padding(.horizontal, 8)
    }
}

// MARK: - Category Header Row

private struct CategoryHeaderRow: View {
    @Binding var category: FileTypeCategory
    let totalCount: Int
    let enabledCount: Int
    let isCollapsed: Bool
    let isHighlighted: Bool
    let shouldFocusName: Bool
    let onDidFocusName: () -> Void
    let onToggleCollapse: () -> Void
    let onDelete: () -> Void
    let onReorderDrag: () -> NSItemProvider

    @FocusState private var nameFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.tertiary)
                .frame(width: FileTypeRow.handleColumnWidth)
                .help("Drag to reorder category")
                .onDrag(onReorderDrag)

            Button(action: onToggleCollapse) {
                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isCollapsed ? "Expand category" : "Collapse category")

            Image(systemName: "folder")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField("Category name", text: $category.name)
                .textFieldStyle(.plain)
                .font(.subheadline.weight(.semibold))
                .focused($nameFocused)
                .frame(minWidth: 100, maxWidth: 220)
                .help("Submenu name shown in Finder")

            if category.menuTitle == nil && !nameFocused {
                Text("Enter a name to show in Finder")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(countLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .frame(width: FileTypeRow.deleteColumnWidth)
            .help("Delete category (file types move to Top Level)")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isHighlighted ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(
                    isHighlighted ? Color.accentColor : Color(nsColor: .separatorColor).opacity(0.45),
                    lineWidth: isHighlighted ? 1.5 : 1
                )
        )
        .onAppear {
            if shouldFocusName {
                DispatchQueue.main.async {
                    nameFocused = true
                    onDidFocusName()
                }
            }
        }
    }

    private var countLabel: String {
        if totalCount == 0 { return "Empty" }
        return "\(enabledCount)/\(totalCount) enabled"
    }
}

// MARK: - Drag & Drop Delegates

/// Moves a dragged file type row as the cursor passes over other rows.
/// In grouped mode, crossing into another section reassigns the row's category.
private struct RowReorderDelegate: DropDelegate {
    let targetID: UUID
    let vm: PreferencesViewModel
    let inGroupedMode: Bool
    @Binding var dragging: DragPayload?
    @Binding var dropHighlight: CategoryDropHighlight?

    func dropEntered(info: DropInfo) {
        guard case .entry(let draggedID) = dragging else { return }
        dropHighlight = nil
        vm.moveEntry(draggedID: draggedID, to: targetID, inGroupedMode: inGroupedMode)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard case .entry = dragging else { return DropProposal(operation: .forbidden) }
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        dropHighlight = nil
        return true
    }
}

/// Handles both dragging a category header (reorders categories) and dropping a
/// file type row onto a category header (assigns the row to that category).
private struct CategoryHeaderDropDelegate: DropDelegate {
    let categoryID: UUID
    let vm: PreferencesViewModel
    @Binding var dragging: DragPayload?
    @Binding var dropHighlight: CategoryDropHighlight?
    @Binding var collapsedCategoryIDs: Set<UUID>

    func dropEntered(info: DropInfo) {
        switch dragging {
        case .category(let draggedCatID):
            vm.moveCategory(draggedID: draggedCatID, to: categoryID)
        case .entry:
            dropHighlight = .category(categoryID)
        case nil:
            break
        }
    }

    func dropExited(info: DropInfo) {
        if dropHighlight == .category(categoryID) {
            dropHighlight = nil
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard dragging != nil else { return DropProposal(operation: .forbidden) }
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        defer {
            dragging = nil
            dropHighlight = nil
        }
        if case .entry(let draggedEntryID) = dragging {
            collapsedCategoryIDs.remove(categoryID)
            vm.moveEntryToCategory(draggedID: draggedEntryID, categoryID: categoryID)
        }
        return true
    }
}

/// Accepts file type row drops onto the Top Level header or an empty section box.
private struct SectionDropDelegate: DropDelegate {
    let categoryID: UUID?
    let highlight: CategoryDropHighlight
    let vm: PreferencesViewModel
    @Binding var dragging: DragPayload?
    @Binding var dropHighlight: CategoryDropHighlight?
    @Binding var collapsedCategoryIDs: Set<UUID>

    func dropEntered(info: DropInfo) {
        guard case .entry = dragging else { return }
        dropHighlight = highlight
    }

    func dropExited(info: DropInfo) {
        if dropHighlight == highlight {
            dropHighlight = nil
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard case .entry = dragging else { return DropProposal(operation: .forbidden) }
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        defer {
            dragging = nil
            dropHighlight = nil
        }
        guard case .entry(let draggedEntryID) = dragging else { return false }
        if let categoryID {
            collapsedCategoryIDs.remove(categoryID)
        }
        vm.moveEntryToCategory(draggedID: draggedEntryID, categoryID: categoryID)
        return true
    }
}

#Preview {
    PreferencesView(vm: PreferencesViewModel(store: nil), onDone: {})
}

/// Opens Settings with no text field focused. When the window is shown, its
/// first text field (the .txt menu label) became first responder with all its
/// text selected, so the next keystroke replaced it. This clears that when the
/// view lands in its window. The window is created fresh on every open
/// (PreferencesWindowController), so this runs once per open; bringing an
/// already open window forward leaves the user's focus alone. Clicking or
/// tabbing into a field works as before.
private struct InitialFocusClearer: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ClearerView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ClearerView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak window] in
                guard let window, window.firstResponder is NSText else { return }
                window.makeFirstResponder(nil)
            }
        }
    }
}
