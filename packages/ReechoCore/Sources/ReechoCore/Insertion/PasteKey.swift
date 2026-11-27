// PasteKey.swift
// Which key to press with Command to paste. The key code of "V" on a US
// keyboard is a different letter on other layouts (Dvorak, AZERTY variants),
// so the key is looked up in the current layout instead of assumed.

public enum PasteKey {
    /// The key code of "V" on a US keyboard, used when the layout has no "v" key.
    public static let fallbackKeyCode: UInt16 = 9

    /// The key code that produces "v" in the current keyboard layout.
    /// - Parameter character: The character a key code produces while Command is held, from the current layout.
    public static func keyCode(character: (UInt16) -> String?) -> UInt16 {
        if character(fallbackKeyCode)?.lowercased() == "v" { return fallbackKeyCode }
        return (0..<128).first { character($0)?.lowercased() == "v" } ?? fallbackKeyCode
    }
}
