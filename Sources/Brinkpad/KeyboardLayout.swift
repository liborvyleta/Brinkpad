import Carbon.HIToolbox
import Foundation

/// Key codes are positions, so the key for a character depends on the layout.
enum KeyboardLayout {
    /// The key that types a character together with ⌘ in the current layout.
    static func keyCode(for character: String) -> UInt16? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        let wanted = character.lowercased()
        return data.withUnsafeBytes { bytes in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            return (0..<UInt16(64)).first { code in
                var dead: UInt32 = 0, length = 0
                var characters = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(
                    layout, code, UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8), UInt32(LMGetKbdType()),
                    OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &characters)
                return status == noErr && String(utf16CodeUnits: characters, count: length) == wanted
            }
        }
    }
}
