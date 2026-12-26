import Carbon
import Testing
@testable import DuoSwitcher

@MainActor
@Suite struct LastWordTests {
    @Test func convertsUnfinishedWordBackAndForth() async throws {
        try await withEditor {
            await $0.type("ghbdtn")
            for expected in ["привет", "ghbdtn", "привет", "ghbdtn"] {
                await $0.doubleShift()
                #expect($0.text == expected)
                #expect($0.layout.language == (expected == "привет" ? "ru" : "en"))
            }
        }
    }

    @Test func convertsFinishedWordWithSpace() async throws {
        try await withEditor {
            $0.settings.autoSwitching = false
            await $0.type("hello ghbdtn ")
            await $0.doubleShift()
            #expect($0.text == "hello привет ")
            await $0.doubleShift()
            #expect($0.text == "hello ghbdtn ")
        }
    }

    @Test func convertsWordsUnknownToDictionary() async throws {
        try await withEditor {
            await $0.type("lf")
            await $0.doubleShift()
            #expect($0.text == "да")
        }
    }

    @Test func manualChoiceIsNotCorrectedBack() async throws {
        try await withEditor {
            await $0.type("hello")
            await $0.doubleShift()
            await $0.type(" ")
            #expect($0.text == "руддщ ")
        }
    }

    @Test func undoesAutoCorrection() async throws {
        try await withEditor {
            await $0.type("ghbdtn ")
            await $0.doubleShift()
            #expect($0.text == "ghbdtn ")
            #expect($0.layout.language == "en")
            await $0.type("⌫ ")
            #expect($0.text == "ghbdtn ")
        }
    }

    @Test func thirdUndoAddsException() async throws {
        try await withEditor { editor in
            var ignored: [String] = []
            editor.switcher.onWordIgnored = { word, _ in ignored.append(word) }
            for round in 1...3 {
                await editor.type("ghbdtn ")
                await editor.doubleShift()
                #expect(editor.settings.isIgnored("ghbdtn") == (round == 3))
            }
            #expect(ignored == ["ghbdtn"])
            await editor.type("ghbdtn ")
            #expect(editor.text == "ghbdtn ghbdtn ghbdtn ghbdtn ")
        }
    }

    @Test func doesNothingWithoutWord() async throws {
        try await withEditor {
            await $0.doubleShift()
            #expect($0.postedCount == 0)
        }
    }

    @Test func slowOrLongTapsDoNotCount() async throws {
        for (hold, gap) in [(0.05, 0.6), (0.32, 0.04)] {
            try await withEditor {
                await $0.type("ghbdtn")
                await $0.doubleTap(kVK_Shift, .maskShift, hold: hold, gap: gap)
                #expect($0.text == "ghbdtn")
            }
        }
    }

    @Test func thirdTapDoesNotConvertAgain() async throws {
        try await withEditor {
            await $0.type("ghbdtn")
            await $0.doubleTap(kVK_Shift, .maskShift, times: 3)
            #expect($0.text == "привет")
        }
    }

    @Test func doesNothingForWordWithDeadKey() async throws {
        try await withEditor(layouts: ["German", "Russian"], current: "German") {
            await $0.press(kVK_ANSI_Equal)
            await $0.type("ghbdtn")
            await $0.doubleShift()
            #expect($0.postedCount == 0)
        }
    }

    @Test func shiftUsedForCapitalsDoesNotCount() async throws {
        try await withEditor {
            for key in [kVK_ANSI_G, kVK_ANSI_H] {
                $0.changeFlags(kVK_Shift, .maskShift)
                await $0.press(key, flags: .maskShift)
                $0.changeFlags(kVK_Shift, [])
            }
            await $0.wait(0.2)
            #expect($0.text == "GH")
        }
    }

    @Test func worksWithCustomShortcut() async throws {
        try await withEditor {
            $0.settings.lastWordTrigger = Trigger(keyCode: UInt16(kVK_F5), flags: [])
            await $0.type("ghbdtn")
            await $0.doubleShift()
            #expect($0.text == "ghbdtn")
            await $0.press(kVK_F5)
            #expect($0.text == "привет")
            await $0.press(kVK_F5, isRepeat: true)
            #expect($0.text == "привет")
        }
    }
}
