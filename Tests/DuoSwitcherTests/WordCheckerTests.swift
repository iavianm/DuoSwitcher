import AppKit
import Testing
@testable import DuoSwitcher

@MainActor
@Suite struct WordCheckerTests {
    @Test(arguments: [
        ("привет", "ru"), ("Привет", "ru"), ("привет,", "ru"), ("«привет»", "ru"), ("кто-то", "ru"),
        ("hello", "en"), ("don't", "en"), ("привіт", "uk"), ("здравей", "bg"),
        ("ПРИВЕТ", "ru"), ("МОСКВА", "ru"), ("КТО-ТО", "ru"), ("NASA", "en"),
    ])
    func acceptsWords(word: String, language: String) {
        #expect(WordChecker.isRealWord(word, language: language))
    }

    @Test(arguments: [
        ("ghbdtn", "en"), ("руддщ", "ru"), ("да", "ru"), ("", "ru"), ("123", "en"),
        ("hello1", "en"), ("hello.world", "en"), ("hello", "xx"),
        ("GHBDTN", "en"), ("РУДДЩ", "ru"),
    ])
    func rejectsNonWords(word: String, language: String) {
        #expect(!WordChecker.isRealWord(word, language: language))
    }

    @Test(arguments: ["en", "ru", "uk", "bg", "de", "fr", "es", "tr"])
    func findsWorkingDictionary(language: String) {
        #expect(WordChecker.hasDictionary(language))
    }

    @Test(arguments: [
        ("el", "ξψφθζβγ"), ("he", "צץקטזגף"), ("ar", "ظضغثذخط"), ("hi", "ठढझघछफथ"), ("ko", "뷁쀍쫣퀧"),
        ("pl", "xqzvkwj"), ("cs", "xqzvkwj"), ("hu", "xqzvkwj"),
    ])
    func neverAcceptsNonsense(language: String, nonsense: String) {
        #expect(!WordChecker.isRealWord(nonsense, language: language))
    }
}
