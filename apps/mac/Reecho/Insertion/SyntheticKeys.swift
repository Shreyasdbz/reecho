// SyntheticKeys.swift
// Posts the key events of insertion: Unicode text strokes, Return, and the
// paste keystroke. Every event carries a marker so the hotkey listener can
// tell Reecho's own events from the user's.

import Carbon.HIToolbox
import CoreGraphics
import ReechoCore

enum SyntheticKeys {
    /// Stored in the `eventSourceUserData` field of every event Reecho posts ("Reecho" in ASCII).
    static let marker: Int64 = 0x5265_6563_686F

    /// Posts a key down and key up.
    /// - Parameter text: Carried by the events in place of the key code's own character.
    static func press(keyCode: CGKeyCode, flags: CGEventFlags = [], text: String? = nil) -> Bool {
        let source = CGEventSource(stateID: .privateState)
        for keyDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: keyDown) else {
                return false
            }
            // Set explicitly, so modifiers the user still holds from the hotkey do not apply.
            event.flags = flags
            if let text {
                let units = Array(text.utf16)
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            }
            event.setIntegerValueField(.eventSourceUserData, value: marker)
            event.post(tap: .cghidEventTap)
        }
        return true
    }

    /// The paste keystroke for the current keyboard layout.
    static func paste() -> Bool {
        press(keyCode: PasteKey.keyCode(character: characterWithCommand), flags: .maskCommand)
    }

    /// The character `keyCode` produces in the current layout while Command is held.
    private static func characterWithCommand(_ keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
            let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes -> OSStatus in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else {
                return OSStatus(paramErr)
            }
            return UCKeyTranslate(
                layout,
                keyCode,
                UInt16(kUCKeyActionDown),
                UInt32(cmdKey >> 8) & 0xFF,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeys,
                characters.count,
                &length,
                &characters
            )
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length)
    }
}

struct KeyEventPoster: KeyEventPosting {
    func post(_ stroke: KeyStroke) async -> Bool {
        switch stroke {
        case .text(let text): SyntheticKeys.press(keyCode: 0, text: text)
        case .lineBreak: SyntheticKeys.press(keyCode: CGKeyCode(kVK_Return))
        }
    }
}
