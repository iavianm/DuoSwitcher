import Carbon
import Testing
@testable import DuoSwitcher

@MainActor
@Suite struct SelectionTests {
    @Test func convertsSelectionAndRestoresClipboard() async throws {
        try await withEditor {
            $0.copy("моё")
            $0.replaceText(with: "ghbdtn vbh", selected: true)
            await $0.doubleOption()
            #expect($0.text == "привет мир")
            #expect($0.layout.language == "ru")
            await $0.wait(1)
            #expect($0.pasteboard.string(forType: .string) == "моё")
        }
    }

    @Test func twoConversionsInRowKeepClipboard() async throws {
        try await withEditor {
            $0.copy("моё")
            $0.replaceText(with: "ghbdtn", selected: true)
            await $0.doubleOption()
            $0.replaceText(with: "руддщ", selected: true)
            await $0.doubleOption()
            #expect($0.text == "hello")
            await $0.wait(1)
            #expect($0.pasteboard.string(forType: .string) == "моё")
        }
    }

    @Test func worksWithCustomShortcut() async throws {
        try await withEditor {
            $0.settings.selectionTrigger = Trigger(keyCode: UInt16(kVK_F6), flags: [])
            $0.replaceText(with: "ghbdtn", selected: true)
            await $0.press(kVK_F6)
            #expect($0.text == "привет")
            let posted = $0.postedCount
            await $0.press(kVK_F6, isRepeat: true)
            #expect($0.postedCount == posted)
        }
    }

    @Test func newCopyIsNotOverwritten() async throws {
        try await withEditor {
            $0.copy("старое")
            $0.replaceText(with: "ghbdtn", selected: true)
            await $0.doubleOption()
            $0.copy("новое")
            await $0.wait(1)
            #expect($0.pasteboard.string(forType: .string) == "новое")
        }
    }

    @Test func emptySelectionTouchesNothing() async throws {
        try await withEditor {
            $0.copy("моё")
            $0.replaceText(with: "ghbdtn", selected: false)
            let changes = $0.pasteboard.changeCount
            await $0.doubleOption()
            #expect($0.text == "ghbdtn")
            #expect($0.postedCount == 0)
            #expect($0.pasteboard.changeCount == changes)
        }
    }

    @Test func wholeLineCopiedWithoutSelectionIsLeftAlone() async throws {
        try await withEditor {
            $0.copy("моё")
            $0.replaceText(with: "ghbdtn\n", selected: true)
            $0.reportsSelection = nil
            await $0.doubleOption()
            #expect($0.text == "ghbdtn\n")
            #expect($0.pasteboard.string(forType: .string) == "моё")
        }
    }

    @Test func textWithoutLettersIsLeftAlone() async throws {
        try await withEditor {
            $0.copy("моё")
            $0.replaceText(with: "123 😀", selected: true)
            await $0.doubleOption()
            #expect($0.text == "123 😀")
            #expect($0.pasteboard.string(forType: .string) == "моё")
        }
    }

    @Test func failedCopyDoesNotBlockTyping() async throws {
        try await withEditor {
            $0.ignoresCopy = true
            $0.replaceText(with: "x", selected: true)
            await $0.doubleOption()
            await $0.wait(1)
            await $0.type("hello ")
            #expect($0.text == "hello ")
        }
    }

    @Test func typingRightAfterConversionIsKept() async throws {
        try await withEditor {
            $0.replaceText(with: "ghbdtn", selected: true)
            await $0.doubleOption()
            await $0.type(" vbh ")
            #expect($0.text == "привет мир ")
        }
    }
}
