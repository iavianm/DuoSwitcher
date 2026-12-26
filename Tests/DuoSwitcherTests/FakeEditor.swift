import AppKit
import Carbon
import Foundation
@testable import DuoSwitcher

@MainActor
final class FakeEditor {
    private(set) var text = ""
    private(set) var layout: KeyboardLayout
    private(set) var postedCount = 0
    var isSelected = false
    var reportsSelection: Bool?
    var ignoresCopy = false
    var frontmostApp = "com.apple.TextEdit"
    let settings: AppSettings
    let pasteboard = NSPasteboard.withUniqueName()
    private(set) var switcher: Switcher!

    private let abc: KeyboardLayout
    private var clock = Date(timeIntervalSince1970: 1_000_000)
    private var sleepers: [(deadline: Date, wake: CheckedContinuation<Void, Never>)] = []
    private var queue: [CGEvent] = []

    init(layouts names: [String] = ["ABC", "Russian"], current: String = "ABC") throws {
        let layouts = try names.map(Layouts.named)
        abc = try Layouts.named("ABC")
        layout = try Layouts.named(current)
        settings = AppSettings(defaults: MemoryDefaults())
        settings.playsSound = false
        makeSwitcher(layouts: layouts)
    }

    private func makeSwitcher(layouts: [KeyboardLayout]) {
        switcher = Switcher(settings: settings, environment: SwitcherEnvironment(
            now: { [unowned self] in clock },
            sleep: { [unowned self] in await sleep($0) },
            post: { [unowned self] in queue.append($0); postedCount += 1 },
            currentLayout: { [unowned self] in layout },
            enabledLayouts: { layouts },
            selectLayout: { [unowned self] in layout = $0; switcher.layoutDidChange() },
            frontmostApp: { [unowned self] in frontmostApp },
            hasSelectedText: { [unowned self] in reportsSelection },
            pasteboard: pasteboard
        ))
    }

    func cleanUp() {
        pasteboard.releaseGlobally()
    }

    func type(_ keys: String, capsLock: Bool = false) async {
        for character in keys { pressCharacter(character, capsLock: capsLock) }
        await wait(0.2)
    }

    func press(_ keyCode: Int, flags: CGEventFlags = [], isRepeat: Bool = false) async {
        send(keyCode, flags: flags, isRepeat: isRepeat)
        await wait(0.1)
    }

    func doubleTap(_ keyCode: Int, _ flag: CGEventFlags, times: Int = 2, hold: Double = 0.05, gap: Double = 0.1) async {
        for _ in 0..<times {
            changeFlags(keyCode, flag)
            await wait(hold)
            changeFlags(keyCode, [])
            await wait(gap)
        }
        await wait(0.2)
    }

    func doubleShift() async { await doubleTap(kVK_Shift, .maskShift) }
    func doubleOption() async { await doubleTap(kVK_Option, .maskAlternate) }

    func changeFlags(_ keyCode: Int, _ flags: CGEventFlags) {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(keyCode), keyDown: true)!
        event.type = .flagsChanged
        event.flags = flags
        deliver(event)
    }

    func click() {
        _ = switcher.handle(type: .leftMouseDown, event: CGEvent(source: nil)!)
    }

    func switchLayoutByHand(to name: String) throws {
        layout = try Layouts.named(name)
        switcher.layoutDidChange()
    }

    func copy(_ string: String) {
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
    }

    func replaceText(with string: String, selected: Bool) {
        text = string
        isSelected = selected
        reportsSelection = selected
    }

    func wait(_ seconds: Double) async {
        let end = clock.addingTimeInterval(seconds)
        await settle()
        while let index = sleepers.indices.min(by: { sleepers[$0].deadline < sleepers[$1].deadline }),
              sleepers[index].deadline <= end {
            let sleeper = sleepers.remove(at: index)
            clock = max(clock, sleeper.deadline)
            sleeper.wake.resume()
            await settle()
        }
        clock = end
    }

    private func settle() async {
        for _ in 0..<10 {
            drain()
            await Task.yield()
        }
        drain()
    }

    private func sleep(_ duration: Duration) async {
        let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        await withCheckedContinuation { sleepers.append((clock.addingTimeInterval(seconds), $0)) }
    }

    private func pressCharacter(_ character: Character, capsLock: Bool) {
        let extra: CGEventFlags = capsLock ? .maskAlphaShift : []
        switch character {
        case " ": send(kVK_Space, flags: extra)
        case "\n": send(kVK_Return, flags: extra)
        case "\t": send(kVK_Tab, flags: extra)
        case "⌫": send(kVK_Delete, flags: extra)
        default:
            for shift in [false, true] {
                for keyCode in 0..<50 where abc.character(keyCode: UInt16(keyCode), shift: shift, capsLock: false) == String(character) {
                    send(keyCode, flags: shift ? extra.union(.maskShift) : extra)
                    return
                }
            }
            preconditionFailure("no key for \(character)")
        }
    }

    private func send(_ keyCode: Int, flags: CGEventFlags, isRepeat: Bool = false) {
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(keyCode), keyDown: isDown)!
            event.flags = flags
            if isRepeat { event.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
            deliver(event)
        }
    }

    private func drain() {
        while !queue.isEmpty { deliver(queue.removeFirst()) }
    }

    private func deliver(_ event: CGEvent) {
        guard switcher.handle(type: event.type, event: event), event.type == .keyDown else { return }
        let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
        if event.flags.contains(.maskCommand) {
            if keyCode == kVK_ANSI_C, isSelected, !ignoresCopy { copy(text) }
            if keyCode == kVK_ANSI_V { insert(pasteboard.string(forType: .string) ?? "") }
            return
        }
        switch keyCode {
        case kVK_Delete: if !text.isEmpty { text.removeLast() }
        case kVK_Return: insert("\n")
        case kVK_Tab: insert("\t")
        case kVK_LeftArrow, kVK_RightArrow, kVK_Escape: break
        default: insert(typedString(event))
        }
    }

    private func typedString(_ event: CGEvent) -> String {
        if event.getIntegerValueField(.eventSourceUserData) != 0,
           event.getIntegerValueField(.keyboardEventKeycode) == 0 {
            var units = [UniChar](repeating: 0, count: 8)
            var length = 0
            event.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &length, unicodeString: &units)
            return String(utf16CodeUnits: units, count: length)
        }
        return layout.character(keyCode: UInt16(event.getIntegerValueField(.keyboardEventKeycode)),
                                shift: event.flags.contains(.maskShift),
                                capsLock: event.flags.contains(.maskAlphaShift)) ?? ""
    }

    private func insert(_ string: String) {
        if isSelected { text = ""; isSelected = false }
        text += string
    }
}

@MainActor
func withEditor(layouts: [String] = ["ABC", "Russian"], current: String = "ABC",
                _ body: (FakeEditor) async throws -> Void) async throws {
    let editor = try FakeEditor(layouts: layouts, current: current)
    defer { editor.cleanUp() }
    try await body(editor)
    await editor.wait(2)
}
