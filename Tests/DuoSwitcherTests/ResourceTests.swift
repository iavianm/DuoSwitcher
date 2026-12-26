import Foundation
import Testing
@testable import DuoSwitcher

@Suite struct ResourceTests {
    private let resources = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Resources")

    private func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: resources.appending(path: path).path)
    }

    @Test func everyFlagHasPicture() {
        for country in Set(FlagKind.languageCountries.values) { #expect(exists("Flags/\(country).svg"), "\(country)") }
        #expect(exists("Flags/LICENSE.txt"))
    }

    @Test func everyLanguageHasTranslation() {
        for language in AppLanguage.allCases where language != .system {
            #expect(exists("\(language.rawValue).lproj/Localizable.stringsdict"), "\(language)")
        }
    }
}
