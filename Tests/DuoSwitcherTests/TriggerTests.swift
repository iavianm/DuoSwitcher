import Carbon
import CoreGraphics
import Testing
@testable import DuoSwitcher

@Suite struct TriggerTests {
    @Test(arguments: [
        Trigger.doubleTap(.shift), .doubleTap(.command), .off,
        Trigger(keyCode: 49, flags: [.maskCommand, .maskShift]),
    ])
    func survivesSaving(trigger: Trigger) {
        #expect(Trigger(stored: trigger.stored, fallback: .doubleTap(.option)) == trigger)
    }

    @Test(arguments: [nil, "", "double", "double:fn", "combo:abc:1", "combo:1", "combo:70000:1", "мусор"])
    func brokenValueFallsBack(stored: String?) {
        #expect(Trigger(stored: stored, fallback: .doubleTap(.option)) == .doubleTap(.option))
    }

    @Test func readsOldFormat() {
        #expect(Trigger(stored: "shift", fallback: .off) == .doubleTap(.shift))
    }

    @Test func ignoresCapsLockInCombo() {
        #expect(Trigger(keyCode: 0, flags: [.maskCommand, .maskAlphaShift]) == Trigger(keyCode: 0, flags: .maskCommand))
    }

    @Test func plainLettersAreNotAllowed() {
        #expect(!Trigger.isAllowedCombo(keyCode: UInt16(kVK_ANSI_A), flags: []))
        #expect(!Trigger.isAllowedCombo(keyCode: UInt16(kVK_ANSI_A), flags: .maskShift))
        #expect(Trigger.isAllowedCombo(keyCode: UInt16(kVK_ANSI_A), flags: .maskControl))
        #expect(Trigger.isAllowedCombo(keyCode: UInt16(kVK_F5), flags: []))
    }

    @Test func doubleTapNeedsExactlyOneModifier() {
        #expect(ModifierTap(flags: .maskShift) == .shift)
        #expect(ModifierTap(flags: [.maskShift, .maskCommand]) == nil)
        #expect(ModifierTap(flags: []) == nil)
    }
}
