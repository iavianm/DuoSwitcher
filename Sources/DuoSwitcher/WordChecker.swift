import AppKit

@MainActor
enum WordChecker {
    static let minimumLetters = 3

    private static var spellLanguages: [String: String] = [:]

    static func spellLanguage(for language: String) -> String? {
        if let cached = spellLanguages[language] { return cached }
        let available = NSSpellChecker.shared.availableLanguages
        let base = language.components(separatedBy: CharacterSet(charactersIn: "-_")).first ?? language
        let match = available.contains(language) ? language
            : available.contains(base) ? base
            : available.first { $0.hasPrefix(base + "_") }
        guard let match, rejectsNonsense(match) else { return nil }
        spellLanguages[language] = match
        return match
    }

    private static func rejectsNonsense(_ spellLanguage: String) -> Bool {
        let exemplars = Locale(identifier: spellLanguage).exemplarCharacterSet ?? .letters
        let letters = exemplars.intersection(.letters).subtracting(.nonBaseCharacters).subtracting(.uppercaseLetters)

        var alphabet: [Character] = []
        for code in UInt32(0x61)...UInt32(0xD7A3) where alphabet.count < 200 {
            if let scalar = Unicode.Scalar(code), letters.contains(scalar) { alphabet.append(Character(scalar)) }
        }
        guard alphabet.count > 10 else { return true }

        for step in [3, 5, 7] {
            var nonsense = ""
            for position in 1...8 { nonsense.append(alphabet[(position * position * step) % alphabet.count]) }
            if !passesSpelling(nonsense, spellLanguage: spellLanguage) { return true }
        }
        return false
    }

    private static func passesSpelling(_ text: String, spellLanguage: String) -> Bool {
        NSSpellChecker.shared.checkSpelling(
            of: text, startingAt: 0, language: spellLanguage,
            wrap: false, inSpellDocumentWithTag: 0, wordCount: nil
        ).location == NSNotFound
    }

    static func hasDictionary(_ language: String) -> Bool {
        spellLanguage(for: language) != nil
    }

    static func isRealWord(_ text: String, language: String) -> Bool {
        guard let spellLanguage = spellLanguage(for: language) else { return false }
        let core = text.trimmingCharacters(in: .punctuationCharacters.union(.symbols).union(.whitespaces))
        let joiners: Set<Character> = ["-", "'", "’"]
        guard core.filter(\.isLetter).count >= minimumLetters,
              core.first?.isLetter == true, core.last?.isLetter == true,
              core.allSatisfy({ $0.isLetter || joiners.contains($0) })
        else { return false }

        let isAllCaps = core == core.uppercased() && core != core.lowercased()
        let word = isAllCaps ? core.prefix(1) + core.dropFirst().lowercased() : core
        return passesSpelling(word, spellLanguage: spellLanguage)
    }
}
