import AppKit

@MainActor
struct SwitcherEnvironment {
    var now: () -> Date
    var sleep: (Duration) async -> Void
    var post: (CGEvent) -> Void
    var currentLayout: () -> KeyboardLayout?
    var enabledLayouts: () -> [KeyboardLayout]
    var selectLayout: (KeyboardLayout) -> Void
    var frontmostApp: () -> String?
    var hasSelectedText: () -> Bool?
    var pasteboard: NSPasteboard

    static let live = SwitcherEnvironment(
        now: { Date() },
        sleep: { try? await Task.sleep(for: $0) },
        post: { $0.post(tap: .cghidEventTap) },
        currentLayout: { KeyboardLayout.current() },
        enabledLayouts: { KeyboardLayout.enabled() },
        selectLayout: { $0.select() },
        frontmostApp: { NSWorkspace.shared.frontmostApplication?.bundleIdentifier },
        hasSelectedText: { focusedElementHasSelectedText() },
        pasteboard: .general
    )

    private static func focusedElementHasSelectedText() -> Bool? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        var focusedValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focusedValue) == .success,
              let focusedValue, CFGetTypeID(focusedValue) == AXUIElementGetTypeID()
        else { return nil }
        let focused = unsafeDowncast(focusedValue, to: AXUIElement.self)

        var textValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(focused, kAXSelectedTextAttribute as CFString, &textValue) == .success,
           let text = textValue as? String {
            return !text.isEmpty
        }
        var rangeValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(focused, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
           let rangeValue, CFGetTypeID(rangeValue) == AXValueGetTypeID() {
            var range = CFRange()
            if AXValueGetValue(unsafeDowncast(rangeValue, to: AXValue.self), .cfRange, &range) {
                return range.length > 0
            }
        }
        return nil
    }
}
