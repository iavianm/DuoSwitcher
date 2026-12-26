import Carbon
import Testing
@testable import DuoSwitcher

@MainActor
@Suite struct AutoCorrectionTests {
    @Test(arguments: [
        ("ghbdtn ", "привет "), ("Ghbdtn ", "Привет "), ("ghbdtn\n", "привет\n"),
        ("ghbdtn vbh ", "привет мир "), ("hello ", "hello "), ("hello world ", "hello world "),
        ("lf ", "lf "), ("xqzvk ", "xqzvk "), ("ghbdtn", "ghbdtn"),
    ])
    func correctsOnlyWrongLayout(keys: String, expected: String) async throws {
        try await withEditor {
            await $0.type(keys)
            #expect($0.text == expected)
        }
    }

    @Test func correctsRussianToEnglish() async throws {
        try await withEditor(current: "Russian") {
            await $0.type("hello ")
            #expect($0.text == "hello ")
            #expect($0.layout.language == "en")
        }
    }

    @Test func switchesLayoutForNextWord() async throws {
        try await withEditor {
            await $0.type("ghbdtn ")
            #expect($0.layout.language == "ru")
            await $0.type("vbh ")
            #expect($0.text == "привет мир ")
        }
    }

    @Test func keepsCapsLock() async throws {
        try await withEditor {
            await $0.type("ghbdtn ", capsLock: true)
            #expect($0.text == "ПРИВЕТ ")
        }
    }

    @Test func keepsKeysTypedDuringCorrection() async throws {
        try await withEditor {
            await $0.type("ghbdtn rfr ltkf ")
            #expect($0.text == "привет как дела ")
        }
    }

    @Test func tabCorrectsOnlyWhenEnabled() async throws {
        try await withEditor {
            await $0.type("ghbdtn\t")
            #expect($0.text == "ghbdtn\t")
        }
        try await withEditor {
            $0.settings.toggle(.tab)
            await $0.type("ghbdtn\t")
            #expect($0.text == "привет\t")
        }
    }

    @Test func respectsSettings() async throws {
        let changes: [(FakeEditor) -> Void] = [
            { $0.settings.autoSwitching = false },
            { $0.settings.toggle(.space) },
            { $0.settings.addIgnoredWord("GHBDTN") },
            { $0.settings.setLayout("com.apple.keylayout.Russian", active: false) },
            { $0.settings.setLayout("com.apple.keylayout.ABC", active: false) },
            { $0.frontmostApp = "com.apple.Terminal" },
            { $0.frontmostApp = "com.jetbrains.rubymine" },
        ]
        for change in changes {
            try await withEditor {
                change($0)
                await $0.type("ghbdtn ")
                #expect($0.text == "ghbdtn ")
                #expect($0.postedCount == 0)
            }
        }
    }

    @Test func waitsAfterManualLayoutSwitch() async throws {
        try await withEditor(current: "Russian") {
            await $0.wait(10)
            try $0.switchLayoutByHand(to: "ABC")
            await $0.type("ghbdtn ")
            #expect($0.text == "ghbdtn ")
            await $0.type("ghbdtn ")
            #expect($0.text == "ghbdtn привет ")
        }
        try await withEditor(current: "Russian") {
            try $0.switchLayoutByHand(to: "ABC")
            await $0.wait(6)
            await $0.type("ghbdtn ")
            #expect($0.text == "привет ")
        }
    }

    @Test func ignoresWordsWithDeadKeys() async throws {
        try await withEditor(layouts: ["German", "Russian"], current: "German") {
            await $0.press(kVK_ANSI_Equal)
            await $0.type("ghbdtn ")
            #expect($0.postedCount == 0)
        }
    }

    @Test func ignoresVeryLongWords() async throws {
        try await withEditor {
            let long = String(repeating: "ghbdtn", count: 10)
            await $0.type(long + " ")
            await $0.doubleShift()
            #expect($0.text == long + " ")
        }
    }
}
