import Foundation
import Testing
@testable import DuoSwitcher

@MainActor
@Suite struct AppSettingsTests {
    private func withDefaults(_ body: (UserDefaults) -> Void) {
        body(MemoryDefaults())
    }

    @Test func firstLaunchValues() {
        withDefaults {
            let settings = AppSettings(defaults: $0)
            #expect(settings.autoSwitching)
            #expect(settings.autoTriggers == [.space, .enter])
            #expect(settings.lastWordTrigger == .doubleTap(.shift))
            #expect(settings.selectionTrigger == .doubleTap(.option))
            #expect(settings.iconStyle == .flag)
            #expect(settings.ignoredWords.isEmpty)
            #expect(settings.excludedApps == AppSettings.defaultExcludedApps)
        }
    }

    @Test func survivesRelaunch() {
        withDefaults {
            let settings = AppSettings(defaults: $0)
            settings.autoSwitching = false
            settings.toggle(.tab)
            settings.toggle(.space)
            settings.skipAfterManualLayoutChange = false
            settings.setLayout("x", active: false)
            settings.playsSound = false
            settings.soundName = "Blow"
            settings.soundVolume = 0.9
            settings.lastWordTrigger = .doubleTap(.control)
            settings.selectionTrigger = .off
            settings.iconStyle = .code
            settings.addIgnoredWord("слово")
            settings.addExcludedApp(bundleID: "com.example.app")

            let again = AppSettings(defaults: $0)
            #expect(!again.autoSwitching)
            #expect(again.autoTriggers == [.tab, .enter])
            #expect(!again.skipAfterManualLayoutChange)
            #expect(!again.isLayoutActive("x"))
            #expect(!again.playsSound)
            #expect(again.soundName == "Blow")
            #expect(again.soundVolume == 0.9)
            #expect(again.lastWordTrigger == .doubleTap(.control))
            #expect(again.selectionTrigger == .off)
            #expect(again.iconStyle == .code)
            #expect(again.isIgnored("Слово"))
            #expect(again.isExcluded(bundleID: "com.example.app"))
        }
    }

    @Test func sameShortcutCannotBeUsedTwice() {
        withDefaults {
            let settings = AppSettings(defaults: $0)
            settings.selectionTrigger = .doubleTap(.shift)
            #expect(settings.lastWordTrigger == .off)
            settings.lastWordTrigger = .doubleTap(.shift)
            #expect(settings.selectionTrigger == .off)
        }
    }

    @Test func ignoredWordsAreCleanAndSorted() {
        withDefaults {
            let settings = AppSettings(defaults: $0)
            for word in [" Яблоко ", "арбуз", "АРБУЗ", "  "] { settings.addIgnoredWord(word) }
            #expect(settings.ignoredWords == ["арбуз", "яблоко"])
            settings.removeIgnoredWord("Арбуз")
            #expect(settings.ignoredWords == ["яблоко"])
        }
    }

    @Test func excludedAppsMatchExactlyOrByFamily() {
        withDefaults {
            let settings = AppSettings(defaults: $0)
            #expect(settings.isExcluded(bundleID: "com.jetbrains.goland"))
            #expect(settings.isExcluded(bundleID: "com.apple.Terminal"))
            #expect(!settings.isExcluded(bundleID: "com.apple.TerminalX"))
            settings.addExcludedApp(bundleID: "com.apple.Terminal")
            #expect(settings.excludedApps.count == AppSettings.defaultExcludedApps.count)
            settings.removeExcludedApp("com.apple.Terminal")
            #expect(!settings.isExcluded(bundleID: "com.apple.Terminal"))
        }
    }

    @Test func layoutCanBeTurnedOffAndOn() {
        withDefaults {
            let settings = AppSettings(defaults: $0)
            settings.setLayout("x", active: false)
            settings.setLayout("x", active: false)
            #expect(settings.disabledLayouts == ["x"])
            settings.setLayout("x", active: true)
            #expect(settings.isLayoutActive("x"))
        }
    }

    @Test func iconStyleReadsOldValue() {
        #expect(MenuBarIconStyle(stored: "text") == .code)
        #expect(MenuBarIconStyle(stored: "code") == .code)
        #expect(MenuBarIconStyle(stored: nil) == .flag)
    }
}
