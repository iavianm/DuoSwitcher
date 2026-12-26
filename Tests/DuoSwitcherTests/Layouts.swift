import Carbon
import Testing
@testable import DuoSwitcher

@MainActor
enum Layouts {
    static func named(_ suffix: String) throws -> KeyboardLayout {
        let filter = [kTISPropertyInputSourceID as String: "com.apple.keylayout." + suffix] as CFDictionary
        let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
        return try #require(list?.first.flatMap(KeyboardLayout.init(source:)), "no layout \(suffix)")
    }
}
