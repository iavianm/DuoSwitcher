import Carbon
import Testing
@testable import DuoSwitcher

@MainActor
@Suite struct EditingTests {
    @Test func leavesRemainderOfErasedText() async throws {
        try await withEditor {
            await $0.type("zz ")
            $0.click()
            await $0.type("⌫ghbdtn ")
            #expect($0.text == "zzghbdtn ")
        }
    }

    @Test func erasedAndRetypedWordIsCorrected() async throws {
        try await withEditor {
            await $0.type("ghb⌫⌫⌫ghbdtn ")
            #expect($0.text == "привет ")
        }
    }

    @Test func fixedTypoIsCorrected() async throws {
        try await withEditor {
            await $0.type("ghbdnn⌫⌫tn ")
            #expect($0.text == "привет ")
        }
    }

    @Test func backspaceOverSpaceContinuesPreviousWord() async throws {
        try await withEditor {
            await $0.type("vb ⌫h ")
            #expect($0.text == "мир ")
        }
    }

    @Test func backspaceRestoresSeveralWords() async throws {
        try await withEditor {
            await $0.type("vb lf ⌫⌫⌫⌫h ")
            #expect($0.text == "мир ")
        }
    }

    @Test func shortcutForgetsWord() async throws {
        try await withEditor {
            await $0.type("ghbdtn")
            await $0.press(kVK_ANSI_S, flags: .maskCommand)
            await $0.doubleShift()
            #expect($0.text == "ghbdtn")
        }
    }

    @Test(arguments: [kVK_LeftArrow, kVK_RightArrow, kVK_Escape])
    func movingCursorForgetsWord(keyCode: Int) async throws {
        try await withEditor {
            await $0.type("ghbdtn")
            await $0.press(keyCode)
            await $0.doubleShift()
            #expect($0.text == "ghbdtn")
        }
    }

    @Test func clickAndAppChangeForgetWord() async throws {
        let actions: [(FakeEditor) -> Void] = [{ $0.click() }, { $0.switcher.forgetLastWords() }]
        for action in actions {
            try await withEditor {
                await $0.type("ghbdtn")
                action($0)
                await $0.doubleShift()
                #expect($0.text == "ghbdtn")
            }
        }
    }
}
