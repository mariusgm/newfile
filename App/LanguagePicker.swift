import SwiftUI

@MainActor
final class LanguageSelection: ObservableObject {
    static let shared = LanguageSelection()
    private let store = SettingsStore.appGroupStore()
    @Published var choice: AppLanguage {
        didSet {
            guard choice != oldValue else { return }
            store?.language = choice
            let alert = NSAlert()
            alert.messageText = L10n.text("Language")
            alert.informativeText = L10n.text("Reopen NewFile to apply the language change. Finder menus update the next time you open them.")
            alert.addButton(withTitle: L10n.text("OK"))
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    private init() {
        choice = store?.language ?? .system
    }
}

struct LanguagePicker: View {
    @ObservedObject private var selection = LanguageSelection.shared

    var body: some View {
        Picker(L10n.text("Language"), selection: $selection.choice) {
            ForEach(AppLanguage.allCases) { language in
                Text(verbatim: language.name).tag(language)
            }
        }
        .pickerStyle(.menu)
    }
}
