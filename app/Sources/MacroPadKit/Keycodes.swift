import Foundation

/// Modifier bits as the firmware expects them in byte 4 of a keyboard frame.
public enum Modifier: Int, Codable, CaseIterable, Sendable, Hashable {
    case control = 0x01
    case shift = 0x02
    case option = 0x04
    case command = 0x08
    // Right-hand bits, confirmed against the vendor protocol for this firmware.
    case rightControl = 0x10
    case rightShift = 0x20
    case rightOption = 0x40
    case rightCommand = 0x80

    /// macOS symbol order used in human labels: ⌃⌥⇧⌘ R⌃R⌥R⇧R⌘
    public static let displayOrder: [Modifier] = [
        .control, .option, .shift, .command,
        .rightControl, .rightOption, .rightShift, .rightCommand,
    ]

    public var isRightHand: Bool { rawValue >= 0x10 }

    public var symbol: String {
        switch self {
        case .control: return "⌃"
        case .option: return "⌥"
        case .shift: return "⇧"
        case .command: return "⌘"
        case .rightControl: return "R⌃"
        case .rightOption: return "R⌥"
        case .rightShift: return "R⇧"
        case .rightCommand: return "R⌘"
        }
    }

    public var name: String {
        switch self {
        case .control: return "control"
        case .option: return "option"
        case .shift: return "shift"
        case .command: return "command"
        case .rightControl: return "right control"
        case .rightOption: return "right option"
        case .rightShift: return "right shift"
        case .rightCommand: return "right command"
        }
    }
}

/// A key the pad can emit: a USB HID keyboard usage plus a readable label.
public struct KeyDefinition: Sendable, Hashable, Identifiable {
    public let name: String
    public let label: String
    public let usage: UInt8
    public let group: String

    public var id: UInt8 { usage }
}

public enum KeyCatalog {
    public static let all: [KeyDefinition] = modifiers + letters + digits + punctuation
        + navigation + function

    /// Modifier state is a *byte*, not a keycode: usages 0xE0-0xE7 are ignored by this
    /// firmware (tested on hardware). The only useful entry here is "no key", which pairs
    /// with the modifier toggles to send a modifier without a keycode.
    public static let modifiers: [KeyDefinition] = [
        KeyDefinition(name: "none", label: "No key (modifier only)", usage: 0x00,
                      group: "Modifiers"),
    ]

    public static let letters: [KeyDefinition] = (0..<26).map { index in
        let letter = String(UnicodeScalar(97 + index)!)
        return KeyDefinition(name: letter, label: letter.uppercased(),
                             usage: UInt8(0x04 + index), group: "Letters")
    }

    public static let digits: [KeyDefinition] = (1...9).map { value in
        KeyDefinition(name: "\(value)", label: "\(value)", usage: UInt8(0x1D + value), group: "Digits")
    } + [KeyDefinition(name: "0", label: "0", usage: 0x27, group: "Digits")]

    public static let punctuation: [KeyDefinition] = [
        ("-", "-", 0x2D), ("=", "=", 0x2E), ("[", "[", 0x2F), ("]", "]", 0x30),
        ("\\", "\\", 0x31), (";", ";", 0x33), ("'", "'", 0x34), ("`", "`", 0x35),
        (",", ",", 0x36), (".", ".", 0x37), ("/", "/", 0x38),
    ].map { KeyDefinition(name: $0.0, label: $0.1, usage: $0.2, group: "Punctuation") }

    public static let navigation: [KeyDefinition] = [
        ("enter", "Return", 0x28), ("esc", "Esc", 0x29), ("backspace", "Delete", 0x2A),
        ("tab", "Tab", 0x2B), ("space", "Space", 0x2C), ("capslock", "Caps Lock", 0x39),
        ("home", "Home", 0x4A), ("end", "End", 0x4D), ("pgup", "Page Up", 0x4B),
        ("pgdn", "Page Down", 0x4E), ("insert", "Insert", 0x49), ("delete", "Fwd Delete", 0x4C),
        ("printscreen", "Print Screen", 0x46), ("scrolllock", "Scroll Lock", 0x47),
        ("pause", "Pause", 0x48),
        ("right", "→", 0x4F), ("left", "←", 0x50), ("down", "↓", 0x51), ("up", "↑", 0x52),
        ("menu", "Menu", 0x65),
    ].map { KeyDefinition(name: $0.0, label: $0.1, usage: $0.2, group: "Navigation") }

    public static let function: [KeyDefinition] = (1...24).map { number in
        // f1..f12 are contiguous at 0x3A..0x45; f13..f24 jump to 0x68..0x73.
        let usage: UInt8 = number <= 12 ? UInt8(0x39 + number) : UInt8(0x5B + number)
        return KeyDefinition(name: "f\(number)", label: "F\(number)", usage: usage, group: "Function")
    }

    /// Keycode that actually holds a modifier down: macOS gives these usages no meaning,
    /// and they sit inside the boot range the firmware accepts (unlike F13-F24).
    public static let carrierKey = KeyDefinition(
        name: "printscreen", label: "Print Screen", usage: 0x46, group: "Navigation"
    )

    public static func definition(usage: UInt8) -> KeyDefinition? {
        all.first { $0.usage == usage }
    }

    public static func from(name: String) -> KeyDefinition? {
        all.first { $0.name == name.lowercased() }
    }

    public static var groups: [String] {
        var seen: [String] = []
        for key in all where !seen.contains(key.group) { seen.append(key.group) }
        return seen
    }

    public static func keys(in group: String) -> [KeyDefinition] {
        all.filter { $0.group == group }
    }
}

/// Consumer-control usages this firmware understands.
public enum MediaAction: UInt8, Codable, CaseIterable, Sendable {
    case playPause = 0xCD
    case previous = 0xB6
    case next = 0xB5
    case mute = 0xE2
    case volumeUp = 0xE9
    case volumeDown = 0xEA
    case stop = 0xB7

    public var label: String {
        switch self {
        case .playPause: return "Play / Pause"
        case .previous: return "Previous Track"
        case .next: return "Next Track"
        case .mute: return "Mute"
        case .volumeUp: return "Volume Up"
        case .volumeDown: return "Volume Down"
        case .stop: return "Stop"
        }
    }

    public var symbol: String {
        switch self {
        case .playPause: return "playpause.fill"
        case .previous: return "backward.fill"
        case .next: return "forward.fill"
        case .mute: return "speaker.slash.fill"
        case .volumeUp: return "speaker.wave.3.fill"
        case .volumeDown: return "speaker.wave.1.fill"
        case .stop: return "stop.fill"
        }
    }
}

public enum MouseButton: UInt8, Codable, CaseIterable, Sendable {
    case left = 0x01
    case right = 0x02
    case middle = 0x04

    public var label: String { rawValue == 0x01 ? "Left click" : rawValue == 0x02 ? "Right click" : "Middle click" }
}

public enum WheelDirection: UInt8, Codable, CaseIterable, Sendable {
    case up = 0x01
    case down = 0xFF

    public var label: String { self == .up ? "Scroll up" : "Scroll down" }
}
