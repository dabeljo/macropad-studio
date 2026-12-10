import Foundation

/// One keystroke inside an assignment: modifiers plus a HID keyboard usage.
public struct Stroke: Codable, Hashable, Sendable {
    public var modifiers: Set<Modifier>
    public var usage: UInt8

    public init(modifiers: Set<Modifier> = [], usage: UInt8) {
        self.modifiers = modifiers
        self.usage = usage
    }

    public var modifierMask: UInt8 {
        modifiers.reduce(UInt8(0)) { $0 | UInt8($1.rawValue) }
    }

    /// Human label such as `⌃⌥P`, `F13`, or `⌘` for a modifier-only stroke.
    public var label: String {
        let symbols = Modifier.displayOrder.filter { modifiers.contains($0) }.map(\.symbol).joined()
        guard usage != 0 else { return symbols.isEmpty ? "—" : symbols }
        if usage == KeyCatalog.carrierKey.usage, !symbols.isEmpty {
            return symbols + " (held)"
        }
        let key = KeyCatalog.definition(usage: usage)?.label ?? String(format: "0x%02X", usage)
        return symbols + key
    }
}

public enum FrameError: LocalizedError, Equatable {
    case badPayloadSize(Int)
    case badLayer(Int)
    case emptyMacro
    case macroTooLong(Int)
    case badLedMode(Int)

    public var errorDescription: String? {
        switch self {
        case .badPayloadSize(let size): return "payload must be 8 bytes, got \(size)"
        case .badLayer(let layer): return "layer must be 1..15, got \(layer)"
        case .emptyMacro: return "an assignment needs at least one keystroke"
        case .macroTooLong(let count): return "firmware stores at most 5 keystrokes, got \(count)"
        case .badLedMode(let mode): return "led mode must be 0..255, got \(mode)"
        }
    }
}

/// Builders for the vendor HID protocol: report ID 3, 8 meaningful bytes, 65 total.
public enum Frames {
    public static let reportID: UInt8 = 3
    public static let payloadSize = 8
    public static let reportSize = 65

    static let typeKeyboard: UInt8 = 0x1
    static let typeMedia: UInt8 = 0x2
    static let typeMouse: UInt8 = 0x3
    static let typeLED: UInt8 = 0x8
    static let opSwitchLayer: UInt8 = 0xA1
    static let opSave: UInt8 = 0xAA
    static let opLED: UInt8 = 0xB0

    public static let maxMacroStrokes = 5

    /// Wrap 8 payload bytes into the 65-byte report buffer.
    public static func report(_ payload: [UInt8]) throws -> [UInt8] {
        guard payload.count == payloadSize else { throw FrameError.badPayloadSize(payload.count) }
        return [reportID] + payload + [UInt8](repeating: 0, count: reportSize - 1 - payloadSize)
    }

    static func byte1(layer: Int, type: UInt8) throws -> UInt8 {
        guard (1...15).contains(layer) else { throw FrameError.badLayer(layer) }
        return UInt8((layer << 4) | Int(type & 0x0F))
    }

    public static func switchLayer(_ layer: Int) throws -> [UInt8] {
        guard (1...15).contains(layer) else { throw FrameError.badLayer(layer) }
        return try report([opSwitchLayer, UInt8(layer), 0, 0, 0, 0, 0, 0])
    }

    public static func save() throws -> [UInt8] {
        try report([opSave, 0xAA, 0, 0, 0, 0, 0, 0])
    }

    public static func saveLED() throws -> [UInt8] {
        try report([opSave, opSwitchLayer, 0, 0, 0, 0, 0, 0])
    }

    public static func keyboard(key: Int, layer: Int = 1, strokes: [Stroke]) throws -> [[UInt8]] {
        guard !strokes.isEmpty else { throw FrameError.emptyMacro }
        guard strokes.count <= maxMacroStrokes else { throw FrameError.macroTooLong(strokes.count) }
        let head = try byte1(layer: layer, type: typeKeyboard)
        let count = UInt8(strokes.count)
        let keyByte = UInt8(truncatingIfNeeded: key)
        var frames = [try report([keyByte, head, count, 0, strokes[0].modifierMask, 0, 0, 0])]
        for (index, stroke) in strokes.enumerated() {
            frames.append(try report([
                keyByte, head, count, UInt8(index + 1), stroke.modifierMask, stroke.usage, 0, 0,
            ]))
        }
        frames.append(try save())
        return frames
    }

    public static func media(key: Int, layer: Int = 1, code: UInt8) throws -> [[UInt8]] {
        let head = try byte1(layer: layer, type: typeMedia)
        return [try report([UInt8(key), head, code, 0, 0, 0, 0, 0]), try save()]
    }

    public static func mouse(key: Int, layer: Int = 1, buttons: UInt8 = 0,
                             wheel: UInt8 = 0, modifier: UInt8 = 0) throws -> [[UInt8]] {
        let head = try byte1(layer: layer, type: typeMouse)
        return [try report([UInt8(key), head, buttons, 0, 0, wheel, modifier, 0]), try save()]
    }

    public static func led(mode: Int) throws -> [[UInt8]] {
        guard (0...255).contains(mode) else { throw FrameError.badLedMode(mode) }
        return [try report([opLED, typeLED, UInt8(mode), 0, 0, 0, 0, 0]), try saveLED()]
    }

    public static func withLayer(_ layer: Int, _ frames: [[UInt8]]) throws -> [[UInt8]] {
        [try switchLayer(layer)] + frames
    }
}

public extension Array where Element == UInt8 {
    /// Space-separated uppercase hex, used by the app's frame log.
    var hex: String { map { String(format: "%02X", $0) }.joined(separator: " ") }
}
