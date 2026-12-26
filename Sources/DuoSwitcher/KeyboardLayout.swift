import Carbon

struct KeyboardLayout {
    let source: TISInputSource
    let id: String
    let language: String
    let name: String
    private let layoutData: Data

    init?(source: TISInputSource) {
        guard
            let idPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID),
            let langsPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages),
            let dataPtr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }

        let languages = Unmanaged<CFArray>.fromOpaque(langsPtr).takeUnretainedValue() as? [String] ?? []
        guard let language = languages.first else { return nil }

        self.source = source
        self.id = Unmanaged<CFString>.fromOpaque(idPtr).takeUnretainedValue() as String
        self.language = language
        if let namePtr = TISGetInputSourceProperty(source, kTISPropertyLocalizedName) {
            self.name = Unmanaged<CFString>.fromOpaque(namePtr).takeUnretainedValue() as String
        } else {
            self.name = language.uppercased()
        }
        self.layoutData = Unmanaged<CFData>.fromOpaque(dataPtr).takeUnretainedValue() as Data
    }

    func character(keyCode: UInt16, shift: Bool, capsLock: Bool) -> String? {
        var modifiers: UInt32 = 0
        if shift { modifiers |= UInt32(shiftKey >> 8) }
        if capsLock { modifiers |= UInt32(alphaLock >> 8) }

        var deadKeyState: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var length = 0

        let status = layoutData.withUnsafeBytes { raw -> OSStatus in
            guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDown), modifiers,
                                  UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit),
                                  &deadKeyState, chars.count, &length, &chars)
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: chars, count: length)
    }

    func isDeadKey(keyCode: UInt16, shift: Bool, capsLock: Bool) -> Bool {
        var modifiers: UInt32 = 0
        if shift { modifiers |= UInt32(shiftKey >> 8) }
        if capsLock { modifiers |= UInt32(alphaLock >> 8) }

        var deadKeyState: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = layoutData.withUnsafeBytes { raw -> OSStatus in
            guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDown), modifiers,
                                  UInt32(LMGetKbdType()), 0,
                                  &deadKeyState, chars.count, &length, &chars)
        }
        return status == noErr && length == 0 && deadKeyState != 0
    }

    func select() {
        TISSelectInputSource(source)
    }

    static func current() -> KeyboardLayout? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else { return nil }
        return KeyboardLayout(source: source)
    }

    static func enabled() -> [KeyboardLayout] {
        let filter = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
            kTISPropertyInputSourceIsSelectCapable as String: true,
        ] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] else {
            return []
        }
        return list.compactMap(KeyboardLayout.init(source:))
    }
}
