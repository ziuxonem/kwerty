import AppKit
import Carbon.HIToolbox

// MARK: - Key codes and names

// Scroll-wheel directions are stored as pseudo key codes, so they work as an original key in any rule.
// Directions are physical (wheel rolled away from you = Up), regardless of natural scrolling.
let scrollUp: Int64 = 1000, scrollDown: Int64 = 1001, scrollLeft: Int64 = 1002, scrollRight: Int64 = 1003

let specialNames: [Int64: String] = [
    123: "←", 124: "→", 125: "↓", 126: "↑", 49: "Space", 36: "Return", 76: "Enter",
    48: "Tab", 51: "Delete", 117: "Fwd Delete", 53: "Esc", 115: "Home", 119: "End",
    116: "Page Up", 121: "Page Down", 122: "F1", 120: "F2", 99: "F3", 118: "F4",
    96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    55: "Left ⌘", 54: "Right ⌘", 56: "Left ⇧", 60: "Right ⇧", 58: "Left ⌥", 61: "Right ⌥",
    59: "Left ⌃", 62: "Right ⌃", 63: "fn",
    scrollUp: "Scroll Up", scrollDown: "Scroll Down", scrollLeft: "Scroll Left", scrollRight: "Scroll Right",
]

/// Modifier keys only send flagsChanged events. For each one: the device-dependent bit
/// that says whether this exact key (left vs right) is down, and its generic flag.
let modifierKeys: [Int64: (device: UInt64, generic: UInt64)] = [
    59: (0x01, CGEventFlags.maskControl.rawValue),   62: (0x2000, CGEventFlags.maskControl.rawValue),
    56: (0x02, CGEventFlags.maskShift.rawValue),     60: (0x04, CGEventFlags.maskShift.rawValue),
    55: (0x08, CGEventFlags.maskCommand.rawValue),   54: (0x10, CGEventFlags.maskCommand.rawValue),
    58: (0x20, CGEventFlags.maskAlternate.rawValue), 61: (0x40, CGEventFlags.maskAlternate.rawValue),
    63: (CGEventFlags.maskSecondaryFn.rawValue, CGEventFlags.maskSecondaryFn.rawValue),
]

/// ⇧⌃⌥⌘. NSEvent.ModifierFlags uses the same bits as CGEventFlags.
let modifierMask: UInt64 = CGEventFlags([.maskShift, .maskControl, .maskAlternate, .maskCommand]).rawValue

func comboName(_ code: Int64, _ mods: UInt64) -> String {
    if code < 0 { return keyName(code) }
    let f = CGEventFlags(rawValue: mods)
    var s = ""
    if f.contains(.maskControl) { s += "⌃" }
    if f.contains(.maskAlternate) { s += "⌥" }
    if f.contains(.maskShift) { s += "⇧" }
    if f.contains(.maskCommand) { s += "⌘" }
    return s + keyName(code)
}

/// The key's label on the current keyboard layout (e.g. "Z" on QWERTY is "Y" on QWERTZ).
func keyName(_ code: Int64) -> String {
    if code < 0 { return "Click to set" }
    if let s = specialNames[code] { return s }
    guard let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
          let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return "Key \(code)" }
    let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
    var dead: UInt32 = 0, len = 0
    var chars = [UniChar](repeating: 0, count: 4)
    let status = data.withUnsafeBytes { buf in
        UCKeyTranslate(buf.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(code),
                       UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                       OptionBits(1 << kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
    }
    if status == noErr, len > 0 { return String(utf16CodeUnits: chars, count: len).uppercased() }
    return "Key \(code)"
}
