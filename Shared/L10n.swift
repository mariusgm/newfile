import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case system, english = "en", simplified = "zh-Hans", traditional = "zh-Hant"
    case spanish = "es", french = "fr"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .system: return L10n.text("Follow System")
        case .english: return "English"
        case .simplified: return "简体中文"
        case .traditional: return "繁體中文"
        case .spanish: return "Español"
        case .french: return "Français"
        }
    }

    func resolved(preferences: [String] = Locale.preferredLanguages) -> AppLanguage {
        guard self == .system else { return self }
        for preference in preferences {
            let parts = preference.lowercased().split { $0 == "-" || $0 == "_" }
            switch parts.first {
            case "en": return .english
            case "es": return .spanish
            case "fr": return .french
            case "zh":
                if parts.contains("hant") { return .traditional }
                if parts.contains("hans") { return .simplified }
                return parts.contains(where: { ["tw", "hk", "mo"].contains($0) }) ? .traditional : .simplified
            default: continue
            }
        }
        return .english
    }

    func resources(in target: Bundle) -> Bundle {
        guard let url = target.url(forResource: resolved().rawValue, withExtension: "lproj"),
              let bundle = Bundle(url: url) else { return target }
        return bundle
    }
}

enum L10n {
    // Keep an editor session in one language. Finder can refresh its labels on each request.
    static let appLanguage: AppLanguage = {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return .system }
        return (SettingsStore.appGroupStore()?.language ?? .system).resolved()
    }()
    static let appBundle = appLanguage.resources(in: .main)

    static var bundle: Bundle {
        guard Bundle.main.bundleURL.pathExtension == "appex" else { return appBundle }
        return (SettingsStore.appGroupStore()?.language ?? .system).resources(in: .main)
    }

    static func text(_ key: String, in bundle: Bundle = L10n.bundle) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }

    static func format(_ key: String, _ argument: CVarArg, in bundle: Bundle = L10n.bundle) -> String {
        String(format: text(key, in: bundle), argument)
    }
}
