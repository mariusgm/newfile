import XCTest

final class LocalizationTests: XCTestCase {
    private func resources(_ language: String) throws -> Bundle {
        let target = Bundle(for: Self.self)
        let url = try XCTUnwrap(target.resourceURL?.appendingPathComponent("\(language).lproj"))
        return try XCTUnwrap(Bundle(url: url))
    }

    func testPresetLabelsRoundTripAcrossLanguages() throws {
        let zh = try resources("zh-Hans")
        let en = try resources("en")
        let data = try JSONEncoder().encode(SeedPresets.builtIns)
        let entries = try JSONDecoder().decode([FileTypeEntry].self, from: data)
        XCTAssertEqual(entries.map { $0.menuTitle(in: zh) }, [
            "新建文本文件", "新建 Markdown 文件", "新建 .env 文件", "新建 JSON 文件",
            "新建 YAML 文件", "新建 Shell 脚本", "新建 .gitignore 文件", "新建 HTML 文件", "新建富文本文件"
        ])
        XCTAssertEqual(entries.map { $0.menuTitle(in: en) }, entries.map(\.displayName))
        XCTAssertEqual(entries[0].baseName, "New Text File")
        XCTAssertEqual(entries[1].baseName, "Untitled")
        XCTAssertEqual(entries.last?.template, "{\\rtf1}")
        XCTAssertEqual(entries, SeedPresets.builtIns)
    }

    func testExplicitAndLegacyNamesSurviveLanguageChanges() throws {
        let zh = try resources("zh-Hans")
        let en = try resources("en")
        let legacy = FileTypeEntry(ext: "txt", baseName: "报告", displayName: "New Text File",
                                   template: "  中文\n", isBuiltIn: true)
        var edited = SeedPresets.builtIns[1]
        edited.editableDisplayName = "New Markdown"
        var custom = FileTypeEntry(ext: "Rproj", baseName: "Project", displayName: "新建项目")
        for entry in [legacy, edited, custom] {
            let data = try JSONEncoder().encode(entry)
            let saved = try JSONDecoder().decode(FileTypeEntry.self, from: data)
            XCTAssertEqual(saved.menuTitle(in: zh), entry.displayName)
            XCTAssertEqual(saved.menuTitle(in: en), entry.displayName)
            XCTAssertEqual(saved, entry)
        }
        custom.displayName = ""
        XCTAssertEqual(custom.menuTitle(in: zh), "新建 .Rproj 文件")
        XCTAssertEqual(custom.menuTitle(in: en), "New .Rproj")
        custom.ext = ""
        XCTAssertEqual(custom.menuTitle(in: zh), "新建文件")
    }

    func testLanguageLookupDoesNotRewriteSettings() throws {
        let suite = "test.Localization.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        var entries = store.fileTypes
        entries[1].enabled = true
        store.fileTypes = entries
        let original = try XCTUnwrap(defaults.data(forKey: "fileTypes"))
        let zh = try resources("zh-Hans")
        let en = try resources("en")
        XCTAssertEqual(store.enabledTypes.map { $0.menuTitle(in: zh) }, ["新建文本文件", "新建 Markdown 文件"])
        XCTAssertEqual(store.enabledTypes.map { $0.menuTitle(in: en) }, ["New Text File", "New Markdown"])
        XCTAssertEqual(defaults.data(forKey: "fileTypes"), original)
    }

    func testEmptyFieldWriteBackKeepsPresetLabel() throws {
        let zh = try resources("zh-Hans")
        var text = SeedPresets.builtIns[0]
        text.editableDisplayName = ""
        XCTAssertEqual(text.menuTitle(in: zh), "新建文本文件")
        XCTAssertEqual(text, SeedPresets.builtIns[0])
        text.editableDisplayName = "笔记"
        text.editableDisplayName = ""
        XCTAssertEqual(text.menuTitle(in: zh), "新建 .txt 文件")
    }

    func testLocalizedArguments() throws {
        let zh = try resources("zh-Hans")
        XCTAssertEqual(L10n.format("Step %ld, complete", 2, in: zh), "第 2 步，已完成")
        XCTAssertEqual(L10n.format("Template for .%@", "Rproj", in: zh), ".Rproj 文件模板")
        XCTAssertEqual(L10n.format("Creates %@, a hidden file", ".env 2", in: zh), "将创建隐藏文件：.env 2")
    }

    func testSystemLanguageOrderAndRegions() {
        let cases: [([String], AppLanguage)] = [
            (["de-DE", "es-MX", "fr"], .spanish),
            (["fr-CA", "en-US"], .french),
            (["zh-HK"], .traditional), (["zh_TW"], .traditional),
            (["zh-Hant-CN"], .traditional), (["zh-Hans-HK"], .simplified),
            (["zh-CN"], .simplified), (["zh-SG"], .simplified),
            (["en-GB", "zh-Hans"], .english), (["ja", "it"], .english), ([], .english)
        ]
        for (preferences, expected) in cases {
            XCTAssertEqual(AppLanguage.system.resolved(preferences: preferences), expected)
        }
    }

    func testLanguageChoicePersistsWithoutRewritingFileTypes() throws {
        let suite = "test.Language.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.language, .system)
        var types = store.fileTypes
        types[0].displayName = "New Text File"
        types[0].baseName = "筆記"
        types[0].template = "  café\n"
        store.fileTypes = types
        let original = try XCTUnwrap(defaults.data(forKey: "fileTypes"))
        for language in AppLanguage.allCases {
            store.language = language
            let reader = SettingsStore(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
            XCTAssertEqual(reader.language, language)
            XCTAssertEqual(reader.fileTypes, types)
            XCTAssertEqual(defaults.data(forKey: "fileTypes"), original)
        }
        defaults.set("unknown", forKey: "interfaceLanguage")
        XCTAssertEqual(store.language, .system)
    }

    func testFiveLocalizedMenus() throws {
        let target = Bundle(for: Self.self)
        let titles: [(AppLanguage, String, String)] = [
            (.english, "New Text File", "New Markdown"),
            (.simplified, "新建文本文件", "新建 Markdown 文件"),
            (.traditional, "新增文字檔", "新增 Markdown 檔案"),
            (.spanish, "Nuevo archivo de texto", "Nuevo archivo Markdown"),
            (.french, "Nouveau fichier texte", "Nouveau fichier Markdown")
        ]
        for (language, text, markdown) in titles {
            let bundle = language.resources(in: target)
            XCTAssertEqual(SeedPresets.builtIns[0].menuTitle(in: bundle), text)
            XCTAssertEqual(SeedPresets.builtIns[1].menuTitle(in: bundle), markdown)
            XCTAssertEqual(language.resolved(preferences: ["de"]), language)
            XCTAssertTrue(L10n.format("Template for .%@", "Rproj", in: bundle).contains(".Rproj"))
        }
    }
}
