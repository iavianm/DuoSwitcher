import Foundation

struct TextConverter {
    let from: KeyboardLayout
    let to: KeyboardLayout
    private let table: [Character: Character]

    init(from: KeyboardLayout, to: KeyboardLayout) {
        self.from = from
        self.to = to
        var table: [Character: Character] = [:]
        for shift in [false, true] {
            for keyCode in UInt16(0)..<UInt16(128) {
                guard let source = Self.singleCharacter(from.character(keyCode: keyCode, shift: shift, capsLock: false)),
                      let target = Self.singleCharacter(to.character(keyCode: keyCode, shift: shift, capsLock: false)),
                      table[source] == nil
                else { continue }
                table[source] = target
            }
        }
        self.table = table
    }

    func convert(_ text: String) -> String {
        String(text.map { table[$0] ?? $0 })
    }

    func letterCount(in text: String) -> Int {
        text.filter { $0.isLetter && table[$0] != nil }.count
    }

    @MainActor
    static func best(for text: String, layouts: [KeyboardLayout], current: KeyboardLayout) -> TextConverter? {
        let others = layouts.filter { $0.id != current.id }
        let candidates = others.map { TextConverter(from: current, to: $0) }
            + others.map { TextConverter(from: $0, to: current) }
        let mostLetters = candidates.map { $0.letterCount(in: text) }.max() ?? 0
        let matching = candidates.filter { $0.letterCount(in: text) == mostLetters }
        guard matching.count > 1 else { return matching.first }

        var best: (converter: TextConverter, words: Int)?
        for converter in matching {
            let words = converter.convert(String(text.prefix(600)))
                .split(whereSeparator: \.isWhitespace)
                .prefix(40)
                .filter { WordChecker.isRealWord(String($0), language: converter.to.language) }
                .count
            if best == nil || words > best!.words { best = (converter, words) }
        }
        return best?.converter
    }

    private static func singleCharacter(_ string: String?) -> Character? {
        guard let string, string.count == 1, let character = string.first,
              !character.isNewline, character.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) })
        else { return nil }
        return character
    }
}
