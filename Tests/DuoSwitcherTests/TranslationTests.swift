import Foundation
import Testing

@Suite struct TranslationTests {
    private static let resources = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Resources")
    private static let macOSNames: Set<String> = [
        "Accessibility", "System & App Protection Override", "Override System Protections",
    ]

    private static func strings(_ language: String) throws -> [String: String] {
        let url = resources.appending(path: "\(language).lproj/Localizable.strings")
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }

    private static func placeholders(_ text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(lld|@)/).map { String($0.output.1) }.sorted()
    }

    @Test(arguments: ["bg", "de", "es", "fr", "pl", "tr", "el", "uk", "he", "ar"])
    func matchesRussian(language: String) throws {
        let russian = try Self.strings("ru"), other = try Self.strings(language)
        #expect(Set(russian.keys).symmetricDifference(other.keys).subtracting(Self.macOSNames).isEmpty)
        for (key, value) in other {
            #expect(!value.isEmpty, "\(key)")
            #expect(Self.placeholders(key) == Self.placeholders(value), "\(key)")
        }
    }
}
