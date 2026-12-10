import Foundation

/// The nine things the pad can tell the host to do, per physical control.
public enum ControlID: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case key1, key2, key3, key4, key5, key6
    case knobLeft, knobPress, knobRight

    public var id: String { rawValue }

    /// Physical key number used by the firmware protocol.
    public var number: Int {
        switch self {
        case .key1: return 1
        case .key2: return 2
        case .key3: return 3
        case .key4: return 4
        case .key5: return 5
        case .key6: return 6
        case .knobLeft: return 13
        case .knobPress: return 14
        case .knobRight: return 15
        }
    }

    public var title: String {
        switch self {
        case .key1, .key2, .key3, .key4, .key5, .key6: return "Key \(number)"
        case .knobLeft: return "Knob ←"
        case .knobPress: return "Knob press"
        case .knobRight: return "Knob →"
        }
    }

    public var isKnob: Bool {
        switch self {
        case .knobLeft, .knobPress, .knobRight: return true
        default: return false
        }
    }

    public static let keys: [ControlID] = [.key1, .key2, .key3, .key4, .key5, .key6]
    public static let knob: [ControlID] = [.knobLeft, .knobPress, .knobRight]
}

/// What a control is programmed to send. Stored in flash, so it travels with the pad.
public enum Action: Codable, Hashable, Sendable {
    case keyboard([Stroke])
    case media(MediaAction)
    case mouse(button: MouseButton?, wheel: WheelDirection?, modifiers: Set<Modifier>)
    case unassigned

    public var summary: String {
        switch self {
        case .keyboard(let strokes):
            return strokes.map(\.label).joined(separator: " ")
        case .media(let media):
            return media.label
        case .mouse(let button, let wheel, let modifiers):
            let prefix = Modifier.displayOrder.filter { modifiers.contains($0) }.map(\.symbol).joined()
            if let button { return prefix + button.label }
            if let wheel { return prefix + wheel.label }
            return "—"
        case .unassigned:
            return "Not set"
        }
    }

    public var isAssigned: Bool {
        if case .unassigned = self { return false }
        return true
    }
}

/// The nine slots plus the backlight choice. Written to Application Support.
public struct Layout: Codable, Sendable {
    public var slots: [String: Action] = [:]
    public var ledMode: Int?

    public init() {}

    public subscript(control: ControlID) -> Action {
        get { slots[control.rawValue] ?? .unassigned }
        set { slots[control.rawValue] = newValue }
    }
}

public enum LayoutStore {
    public static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appending(path: "macropad").appending(path: "app-layout.json")
    }

    public static func load() -> Layout {
        guard let data = try? Data(contentsOf: fileURL) else { return Layout() }
        return (try? JSONDecoder().decode(Layout.self, from: data)) ?? Layout()
    }

    public static func save(_ layout: Layout) throws {
        let url = fileURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(layout).write(to: url, options: .atomic)
    }
}

/// Turns an `Action` into the exact reports the firmware expects.
public enum AssignmentWriter {
    public static func frames(for action: Action, control: ControlID,
                              layer: Int = 1) throws -> [[UInt8]] {
        switch action {
        case .keyboard(let strokes):
            return try Frames.withLayer(
                layer, Frames.keyboard(key: control.number, layer: layer, strokes: strokes)
            )
        case .media(let media):
            return try Frames.withLayer(
                layer, Frames.media(key: control.number, layer: layer, code: media.rawValue)
            )
        case .mouse(let button, let wheel, let modifiers):
            let mask = modifiers.reduce(UInt8(0)) { $0 | UInt8($1.rawValue) }
            return try Frames.withLayer(
                layer, Frames.mouse(key: control.number, layer: layer,
                                    buttons: button?.rawValue ?? 0,
                                    wheel: wheel?.rawValue ?? 0,
                                    modifier: mask)
            )
        case .unassigned:
            throw FrameError.emptyMacro
        }
    }
}
