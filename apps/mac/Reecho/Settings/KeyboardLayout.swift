// Reads printable keycaps from the macOS keyboard layout without changing the active input source.

import Carbon
import Foundation

@MainActor
enum KeyboardLayout {
    static func keyLabels(
        source: TISInputSource? = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
        holdingCommand: Bool = false
    ) -> [UInt16: String] {
        guard let source, let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return [:]
        }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
        defer { withExtendedLifetime(data) {} }
        guard let bytes = CFDataGetBytePtr(data) else { return [:] }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        let keyboardType = UInt32(LMGetKbdType())
        let action = UInt16(holdingCommand ? kUCKeyActionDown : kUCKeyActionDisplay)
        let modifiers = holdingCommand ? UInt32(cmdKey >> 8) & 0xFF : 0
        var labels: [UInt16: String] = [:]
        // The printable letter, number and punctuation positions. Navigation keys use named glyphs in Core.
        for code: UInt16 in 0...50 {
            var deadKeys: UInt32 = 0
            var length = 0
            var output = [UniChar](repeating: 0, count: 8)
            let result = UCKeyTranslate(
                layout, code, action, modifiers, keyboardType, OptionBits(kUCKeyTranslateNoDeadKeysMask),
                &deadKeys, output.count, &length, &output)
            guard result == noErr, length > 0 else { continue }
            let label = String(decoding: output.prefix(length), as: UTF16.self)
            if label.rangeOfCharacter(from: .controlCharacters.union(.whitespacesAndNewlines)) == nil {
                labels[code] = label.uppercased()
            }
        }
        return labels
    }
}
