import Testing
@testable import DuoSwitcher

@MainActor
@Suite struct TextConverterTests {
    @Test(arguments: [
        ("ghbdtn", "привет"),
        ("Ghbdtn", "Привет"),
        ("GHBDTN", "ПРИВЕТ"),
        ("ghbdtn vbh", "привет мир"),
        ("[jhjij", "хорошо"),
        ("'nj", "это"),
        ("", ""),
    ])
    func englishToRussianAndBack(typed: String, expected: String) throws {
        let abc = try Layouts.named("ABC"), russian = try Layouts.named("Russian")
        #expect(TextConverter(from: abc, to: russian).convert(typed) == expected)
        #expect(TextConverter(from: russian, to: abc).convert(expected) == typed)
    }

    @Test func keepsWhatLayoutCannotType() throws {
        let converter = TextConverter(from: try Layouts.named("ABC"), to: try Layouts.named("Russian"))
        #expect(converter.convert("123 😀\nghbdtn") == "123 😀\nпривет")
    }

    @Test func picksDirectionByLetters() throws {
        let abc = try Layouts.named("ABC"), russian = try Layouts.named("Russian")
        for current in [abc, russian] {
            let toRussian = try #require(TextConverter.best(for: "ghbdtn", layouts: [abc, russian], current: current))
            let toEnglish = try #require(TextConverter.best(for: "руддщ", layouts: [abc, russian], current: current))
            #expect(toRussian.convert("ghbdtn") == "привет")
            #expect(toEnglish.convert("руддщ") == "hello")
        }
    }

    @Test(.needsUkrainianAndBulgarian) func picksLanguageByDictionaryWithThreeLayouts() throws {
        let abc = try Layouts.named("ABC")
        let layouts = [abc, try Layouts.named("Russian"), try Layouts.named("Ukrainian-PC")]
        let russian = try #require(TextConverter.best(for: "ghbdtn", layouts: layouts, current: abc))
        let ukrainian = try #require(TextConverter.best(for: "ghbdsn", layouts: layouts, current: abc))
        #expect(russian.to.language == "ru")
        #expect(ukrainian.convert("ghbdsn") == "привіт")
    }

    @Test func noConverterForSingleLayout() throws {
        let abc = try Layouts.named("ABC")
        #expect(TextConverter.best(for: "ghbdtn", layouts: [abc], current: abc) == nil)
    }

    @Test func findsDeadKeys() throws {
        let german = try Layouts.named("German"), abc = try Layouts.named("ABC")
        #expect(german.isDeadKey(keyCode: 24, shift: false, capsLock: false))
        #expect(!german.isDeadKey(keyCode: 0, shift: false, capsLock: false))
        #expect(!abc.isDeadKey(keyCode: 24, shift: false, capsLock: false))
    }
}
