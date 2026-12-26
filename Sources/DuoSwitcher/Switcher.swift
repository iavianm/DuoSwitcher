import AppKit
import Carbon

private let syntheticMarker: Int64 = 0x4455_4F53

private struct TypedKey {
    let keyCode: UInt16
    let shift: Bool
    let capsLock: Bool
}

private struct TypedWord {
    var keys: [TypedKey] = []
    var isUncountable = false
    var skipsAutoCorrection = false

    var isEmpty: Bool { keys.isEmpty }
}

@MainActor
final class Switcher {
    private let settings: AppSettings
    private let environment: SwitcherEnvironment

    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var word = TypedWord()
    private var lastWord = TypedWord()
    private var previousWords: [TypedWord] = []

    private struct Correction {
        let original: String
        let replacement: String
        let trailing: String
        let from: KeyboardLayout
        let isAutomatic: Bool
    }
    private var lastCorrection: Correction?

    static let undosBeforeIgnore = 3

    var onWordIgnored: ((_ word: String, _ replacement: String) -> Void)?

    private var undoCounts: [String: Int] {
        didSet { settings.defaults.set(undoCounts, forKey: "undoCounts") }
    }

    private var previousModifiers: CGEventFlags = []
    private var tapKeyDown: ModifierTap?
    private var tapKeyDownAt: Date?
    private var modifierUsedWithOtherKey = false
    private var lastTap: (key: ModifierTap, at: Date)?

    private var programmaticSwitchAt: Date?
    private var manualSwitchAt: Date?
    private var wordStartedAt: Date?
    private var clipboardToRestore: (items: [NSPasteboardItem], changeCount: Int)?
    private static let manualSwitchWindow: TimeInterval = 5

    private var isCorrecting = false
    private var heldEvents: [CGEvent] = []

    private let eventSource = CGEventSource(stateID: .privateState)

    init(settings: AppSettings = .shared, environment: SwitcherEnvironment = .live) {
        self.settings = settings
        self.environment = environment
        undoCounts = settings.defaults.dictionary(forKey: "undoCounts") as? [String: Int] ?? [:]
    }

    func start() -> Bool {
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let switcher = Unmanaged<Switcher>.fromOpaque(refcon).takeUnretainedValue()
                let pass = MainActor.assumeIsolated { switcher.handle(type: type, event: event) }
                return pass ? Unmanaged.passUnretained(event) : nil
            },
            userInfo: refcon
        ) else { return false }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        tapSource = source

        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.layoutDidChange() }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.forgetLastWords() }
        }
        return true
    }

    var isRunning: Bool {
        guard let tap else { return false }
        return CGEvent.tapIsEnabled(tap: tap)
    }

    func resume() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }

    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        CFMachPortInvalidate(tap)
        self.tap = nil
        tapSource = nil
        isCorrecting = false
        heldEvents.removeAll()
        forgetLastWords()
        debugLog("event tap removed")
    }

    func handle(type: CGEventType, event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if AXIsProcessTrusted() {
                if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            } else {
                stop()
            }
            return true
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            forgetLastWords()
            lastTap = nil
            modifierUsedWithOtherKey = true
            return true
        default:
            break
        }

        if event.getIntegerValueField(.eventSourceUserData) == syntheticMarker {
            return true
        }

        if isCorrecting {
            if let copy = event.copy() { heldEvents.append(copy) }
            return false
        }

        if type == .flagsChanged {
            handleFlagsChanged(event)
            return true
        }
        guard type == .keyDown else { return true }
        return handleKeyDown(event)
    }

    private func handleKeyDown(_ event: CGEvent) -> Bool {
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags

        modifierUsedWithOtherKey = true
        lastTap = nil

        let pressed = Trigger(keyCode: keyCode, flags: flags)
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if pressed == settings.lastWordTrigger {
            if !isRepeat { handleLastWordGesture() }
            return false
        }
        if pressed == settings.selectionTrigger {
            if !isRepeat { convertSelection() }
            return false
        }

        if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
            forgetLastWords()
            return true
        }

        switch Int(keyCode) {
        case kVK_Delete:
            eraseLastKey()
            return true
        case kVK_Space:
            return finishWord(terminator: event, autoCorrect: settings.autoTriggers.contains(.space))
        case kVK_Return, kVK_ANSI_KeypadEnter:
            return finishWord(terminator: event, autoCorrect: settings.autoTriggers.contains(.enter))
        case kVK_Tab:
            return finishWord(terminator: event, autoCorrect: settings.autoTriggers.contains(.tab))
        case kVK_Escape, kVK_ForwardDelete,
             kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow,
             kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown:
            forgetLastWords()
            return true
        default:
            let key = TypedKey(keyCode: keyCode,
                               shift: flags.contains(.maskShift),
                               capsLock: flags.contains(.maskAlphaShift))
            let layout = environment.currentLayout()
            let isDeadKey = layout?.isDeadKey(keyCode: key.keyCode, shift: key.shift, capsLock: key.capsLock) ?? false
            if let layout, isDeadKey || isPrintable(key, in: layout) {
                if word.isEmpty {
                    lastWord = TypedWord()
                    lastCorrection = nil
                    wordStartedAt = environment.now()
                }
                if word.keys.count >= 40 || isDeadKey { word.isUncountable = true }
                if word.keys.count < 200 { word.keys.append(key) }
            } else {
                forgetLastWords()
            }
            return true
        }
    }

    private func eraseLastKey() {
        lastCorrection = nil
        lastWord = TypedWord()
        guard let key = word.keys.popLast() else {
            word = previousWords.popLast() ?? TypedWord(skipsAutoCorrection: true)
            return
        }
        let produced = environment.currentLayout()?
            .character(keyCode: key.keyCode, shift: key.shift, capsLock: key.capsLock)
        if (produced?.count ?? 1) > 1 { word.isUncountable = true }
        if word.isEmpty, !word.isUncountable, !word.skipsAutoCorrection { word = TypedWord() }
    }

    private func finishWord(terminator: CGEvent, autoCorrect: Bool) -> Bool {
        let finished = word
        let keys = finished.keys
        let isSpace = event(terminator, is: kVK_Space)
        word = TypedWord()
        if isSpace {
            previousWords.append(finished)
            if previousWords.count > 100 { previousWords.removeFirst() }
        } else {
            previousWords.removeAll()
        }
        if keys.isEmpty {
            lastWord = TypedWord()
            lastCorrection = nil
            return true
        }

        lastWord = isSpace && !finished.isUncountable ? finished : TypedWord()
        lastCorrection = nil
        let skipBecauseOfManualSwitch = settings.skipAfterManualLayoutChange && startedRightAfterManualSwitch()
        manualSwitchAt = nil

        guard autoCorrect, settings.autoSwitching, !skipBecauseOfManualSwitch,
              !finished.isUncountable, !finished.skipsAutoCorrection,
              keys.count >= WordChecker.minimumLetters,
              !isFrontmostAppExcluded(),
              let current = environment.currentLayout(),
              settings.isLayoutActive(current.id),
              WordChecker.hasDictionary(current.language),
              let typed = text(of: keys, in: current),
              !settings.isIgnored(typed),
              !WordChecker.isRealWord(typed, language: current.language)
        else { return true }

        for target in activeLayouts() where target.language != current.language {
            guard let converted = text(of: keys, in: target), converted != typed,
                  WordChecker.isRealWord(converted, language: target.language)
            else { continue }

            debugLog("correcting: \(typed) → \(converted)")
            if let held = terminator.copy() {
                held.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
                heldEvents.append(held)
            }
            correct(erasing: typed.count, with: converted, switchingTo: target)
            lastWord = TypedWord()
            lastCorrection = isSpace
                ? Correction(original: typed, replacement: converted, trailing: " ", from: current, isAutomatic: true)
                : nil
            return false
        }
        return true
    }

    private func correct(erasing count: Int, with replacement: String, switchingTo target: KeyboardLayout) {
        isCorrecting = true

        for _ in 0..<count { postKey(CGKeyCode(kVK_Delete)) }
        if !replacement.isEmpty { postText(replacement) }
        select(target)
        playCorrectionSound()

        Task { @MainActor in
            await self.environment.sleep(.milliseconds(50))
            self.releaseHeldEvents()
        }
    }

    private func releaseHeldEvents() {
        isCorrecting = false
        let events = heldEvents
        heldEvents.removeAll()
        for event in events { environment.post(event) }
    }

    private func handleFlagsChanged(_ event: CGEvent) {
        let modifiers = event.flags.intersection([.maskShift, .maskAlternate, .maskCommand, .maskControl])
        defer { previousModifiers = modifiers }
        let now = environment.now()

        if previousModifiers.isEmpty, let key = ModifierTap(flags: modifiers) {
            tapKeyDown = key
            tapKeyDownAt = now
            modifierUsedWithOtherKey = false
            return
        }

        defer { tapKeyDown = nil }
        guard modifiers.isEmpty, let key = tapKeyDown, previousModifiers == key.flag,
              let downAt = tapKeyDownAt, !modifierUsedWithOtherKey, now.timeIntervalSince(downAt) < 0.3
        else {
            lastTap = nil
            return
        }

        if let last = lastTap, last.key == key, now.timeIntervalSince(last.at) < 0.4 {
            lastTap = nil
            if settings.lastWordTrigger == .doubleTap(key) {
                handleLastWordGesture()
            } else if settings.selectionTrigger == .doubleTap(key) {
                convertSelection()
            }
        } else {
            lastTap = (key, now)
        }
    }

    private func handleLastWordGesture() {
        if let correction = lastCorrection {
            undo(correction)
        } else if !word.isEmpty {
            guard !word.isUncountable else { return }
            word.skipsAutoCorrection = true
            convertManually(word.keys, trailing: "")
        } else if !lastWord.isEmpty {
            skipAutoCorrectionOfPreviousWord()
            convertManually(lastWord.keys, trailing: " ")
            lastWord = TypedWord()
        }
    }

    private func undo(_ correction: Correction) {
        debugLog("flipping: \(correction.replacement) → \(correction.original)")
        if correction.trailing.isEmpty {
            word.skipsAutoCorrection = true
        } else {
            skipAutoCorrectionOfPreviousWord()
        }
        if correction.isAutomatic {
            countUndo(of: correction.original, replacement: correction.replacement)
        }
        let previousLayout = environment.currentLayout() ?? correction.from
        correct(erasing: correction.replacement.count + correction.trailing.count,
                with: correction.original + correction.trailing,
                switchingTo: correction.from)
        lastCorrection = Correction(original: correction.replacement, replacement: correction.original,
                                    trailing: correction.trailing, from: previousLayout, isAutomatic: false)
    }

    private func skipAutoCorrectionOfPreviousWord() {
        guard !previousWords.isEmpty else { return }
        previousWords[previousWords.count - 1].skipsAutoCorrection = true
    }

    private func countUndo(of word: String, replacement: String) {
        let key = word.lowercased()
        let count = undoCounts[key, default: 0] + 1
        if count >= Self.undosBeforeIgnore {
            undoCounts[key] = nil
            settings.addIgnoredWord(key)
            debugLog("added to exceptions: \(word)")
            onWordIgnored?(word, replacement)
        } else {
            undoCounts[key] = count
            debugLog("undos for '\(word)': \(count) of \(Self.undosBeforeIgnore)")
        }
    }

    private func convertManually(_ keys: [TypedKey], trailing: String) {
        guard let current = environment.currentLayout() else { return }
        let others = activeLayouts().filter { $0.id != current.id }
        let target = others.first { layout in
            text(of: keys, in: layout).map { WordChecker.isRealWord($0, language: layout.language) } ?? false
        } ?? others.first
        guard let target, let original = text(of: keys, in: current), let converted = text(of: keys, in: target)
        else { return }

        debugLog("manual: \(original) → \(converted)")
        correct(erasing: original.count + trailing.count, with: converted + trailing, switchingTo: target)
        lastCorrection = Correction(original: original, replacement: converted, trailing: trailing,
                                    from: current, isAutomatic: false)
    }

    private func convertSelection() {
        guard !isCorrecting, let current = environment.currentLayout() else { return }
        let selection = environment.hasSelectedText()
        if selection == false {
            debugLog("selection: nothing selected")
            return
        }
        let pasteboard = environment.pasteboard
        let saved = clipboardToRestore?.changeCount == pasteboard.changeCount
            ? clipboardToRestore?.items ?? []
            : Self.snapshot(of: pasteboard)
        let changeCount = pasteboard.changeCount

        isCorrecting = true
        forgetLastWords()
        postKey(CGKeyCode(kVK_ANSI_C), flags: .maskCommand)

        Task { @MainActor in
            defer { self.releaseHeldEvents() }

            var copied = false
            for _ in 0..<30 {
                await self.environment.sleep(.milliseconds(10))
                if pasteboard.changeCount != changeCount { copied = true; break }
            }
            guard copied else { return }
            guard let text = pasteboard.string(forType: .string), !text.isEmpty,
                  selection == true || !Self.looksLikeWholeLineCopy(text),
                  let converter = TextConverter.best(for: text, layouts: self.activeLayouts(), current: current),
                  converter.letterCount(in: text) > 0
            else {
                Self.restore(saved, to: pasteboard)
                return
            }

            let converted = converter.convert(text)
            debugLog("selection: \(text.count) characters, \(converter.from.language) → \(converter.to.language)")
            pasteboard.clearContents()
            pasteboard.setString(converted, forType: .string)
            let ourChangeCount = pasteboard.changeCount
            self.clipboardToRestore = (saved, ourChangeCount)
            self.postKey(CGKeyCode(kVK_ANSI_V), flags: .maskCommand)
            self.select(converter.to)
            self.playCorrectionSound()

            self.restoreClipboardLater(changeCount: ourChangeCount)

            await self.environment.sleep(.milliseconds(50))
        }
    }

    private func restoreClipboardLater(changeCount: Int) {
        Task { @MainActor in
            await self.environment.sleep(.milliseconds(550))
            guard let pending = self.clipboardToRestore, pending.changeCount == changeCount else { return }
            self.clipboardToRestore = nil
            if self.environment.pasteboard.changeCount == changeCount {
                Self.restore(pending.items, to: self.environment.pasteboard)
            }
        }
    }

    private static func looksLikeWholeLineCopy(_ text: String) -> Bool {
        text.hasSuffix("\n") && !text.dropLast().contains("\n")
    }

    private func playCorrectionSound() {
        guard settings.playsSound else { return }
        settings.playSound()
    }

    private static func snapshot(of pasteboard: NSPasteboard) -> [NSPasteboardItem] {
        (pasteboard.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }

    private static func restore(_ items: [NSPasteboardItem], to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        if !items.isEmpty { pasteboard.writeObjects(items) }
    }

    private func activeLayouts() -> [KeyboardLayout] {
        environment.enabledLayouts().filter { settings.isLayoutActive($0.id) }
    }

    private func select(_ layout: KeyboardLayout) {
        programmaticSwitchAt = environment.now()
        environment.selectLayout(layout)
    }

    func layoutDidChange() {
        if let programmaticSwitchAt, environment.now().timeIntervalSince(programmaticSwitchAt) < 0.8 { return }
        manualSwitchAt = environment.now()
    }

    private func startedRightAfterManualSwitch() -> Bool {
        guard let manualSwitchAt else { return false }
        let start = wordStartedAt ?? environment.now()
        return start >= manualSwitchAt.addingTimeInterval(-0.3)
            && start.timeIntervalSince(manualSwitchAt) < Self.manualSwitchWindow
    }

    func forgetLastWords() {
        word = TypedWord()
        lastWord = TypedWord()
        previousWords.removeAll()
        lastCorrection = nil
    }

    private func event(_ event: CGEvent, is keyCode: Int) -> Bool {
        Int(event.getIntegerValueField(.keyboardEventKeycode)) == keyCode
    }

    private func text(of keys: [TypedKey], in layout: KeyboardLayout) -> String? {
        var result = ""
        for key in keys {
            guard let char = layout.character(keyCode: key.keyCode, shift: key.shift, capsLock: key.capsLock)
            else { return nil }
            result += char
        }
        return result
    }

    private func isPrintable(_ key: TypedKey, in layout: KeyboardLayout) -> Bool {
        guard let char = layout.character(keyCode: key.keyCode, shift: key.shift, capsLock: key.capsLock),
              let scalar = char.unicodeScalars.first
        else { return false }
        return !CharacterSet.controlCharacters.contains(scalar)
    }

    private func isFrontmostAppExcluded() -> Bool {
        guard let bundleID = environment.frontmostApp() else { return false }
        return settings.isExcluded(bundleID: bundleID)
    }

    private func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags = []) {
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: eventSource, virtualKey: keyCode, keyDown: isDown)
            else { continue }
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
            environment.post(event)
        }
    }

    private func postText(_ text: String) {
        for character in text {
            var units = Array(String(character).utf16)
            for isDown in [true, false] {
                guard let event = CGEvent(keyboardEventSource: eventSource, virtualKey: 0, keyDown: isDown)
                else { continue }
                event.flags = []
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: &units)
                event.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
                environment.post(event)
            }
        }
    }
}
