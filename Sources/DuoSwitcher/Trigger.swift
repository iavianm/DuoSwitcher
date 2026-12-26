import AppKit
import Carbon

enum ModifierTap: String, CaseIterable, Identifiable {
    case shift, option, control, command

    var id: String { rawValue }

    var flag: CGEventFlags {
        switch self {
        case .shift: .maskShift
        case .option: .maskAlternate
        case .control: .maskControl
        case .command: .maskCommand
        }
    }

    init?(flags: CGEventFlags) {
        guard let match = Self.allCases.first(where: { $0.flag == flags }) else { return nil }
        self = match
    }
}

enum Trigger: Hashable {
    case doubleTap(ModifierTap)
    case combo(keyCode: UInt16, modifiers: UInt64)
    case off

    static let modifierMask: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]

    init(keyCode: UInt16, flags: CGEventFlags) {
        self = .combo(keyCode: keyCode, modifiers: flags.intersection(Self.modifierMask).rawValue)
    }

    init(stored: String?, fallback: Trigger) {
        guard let stored else { self = fallback; return }
        let parts = stored.split(separator: ":").map(String.init)
        switch parts.first {
        case "double" where parts.count == 2:
            self = ModifierTap(rawValue: parts[1]).map(Trigger.doubleTap) ?? fallback
        case "combo" where parts.count == 3:
            if let keyCode = UInt16(parts[1]), let modifiers = UInt64(parts[2]) {
                self = .combo(keyCode: keyCode, modifiers: modifiers)
            } else {
                self = fallback
            }
        case "off":
            self = .off
        default:
            self = ModifierTap(rawValue: stored).map(Trigger.doubleTap) ?? fallback
        }
    }

    var stored: String {
        switch self {
        case .doubleTap(let tap): "double:\(tap.rawValue)"
        case .combo(let keyCode, let modifiers): "combo:\(keyCode):\(modifiers)"
        case .off: "off"
        }
    }

    static func isAllowedCombo(keyCode: UInt16, flags: CGEventFlags) -> Bool {
        let modifiers = flags.intersection([.maskCommand, .maskControl, .maskAlternate])
        return !modifiers.isEmpty || functionKeys[Int(keyCode)] != nil
    }

    @MainActor
    var title: String {
        switch self {
        case .doubleTap(.shift): String(localized: "Double ⇧ Shift")
        case .doubleTap(.option): String(localized: "Double ⌥ Option")
        case .doubleTap(.control): String(localized: "Double ⌃ Control")
        case .doubleTap(.command): String(localized: "Double ⌘ Command")
        case .combo(let keyCode, let modifiers): Self.symbols(for: CGEventFlags(rawValue: modifiers)) + Self.keyName(keyCode)
        case .off: String(localized: "Not set")
        }
    }

    private static func symbols(for flags: CGEventFlags) -> String {
        var result = ""
        if flags.contains(.maskControl) { result += "⌃" }
        if flags.contains(.maskAlternate) { result += "⌥" }
        if flags.contains(.maskShift) { result += "⇧" }
        if flags.contains(.maskCommand) { result += "⌘" }
        return result
    }

    private static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18",
        kVK_F19: "F19",
    ]

    private static let specialKeys: [Int: String] = [
        kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]

    @MainActor
    private static func keyName(_ keyCode: UInt16) -> String {
        if Int(keyCode) == kVK_Space { return String(localized: "Space") }
        if let name = functionKeys[Int(keyCode)] ?? specialKeys[Int(keyCode)] { return name }
        let layouts = KeyboardLayout.enabled()
        let latin = layouts.first { $0.language == "en" } ?? KeyboardLayout.current()
        return latin?.character(keyCode: keyCode, shift: false, capsLock: false)?.uppercased() ?? "#\(keyCode)"
    }
}
