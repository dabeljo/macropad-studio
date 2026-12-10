import Foundation

/// A named macOS action expressed as the HID keystrokes that trigger it.
///
/// Two kinds exist, and the difference matters to anyone using this app:
///  * `native` — macOS ships a default shortcut, so the pad alone does it, forever,
///    with nothing running.
///  * `requiresShortcut` — there is no HID for it (launching one specific app, running
///    a Shortcut). The pad sends a free trigger combo and Shortcuts.app does the work.
public struct ActionPreset: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable {
        case native
        case requiresShortcut
    }

    public let id: String
    public let name: String
    public let category: String
    public let strokes: [Stroke]
    public let kind: Kind

    public init(_ id: String, _ name: String, _ category: String,
                _ strokes: [Stroke], kind: Kind = .native) {
        self.id = id
        self.name = name
        self.category = category
        self.strokes = strokes
        self.kind = kind
    }

    /// Symbols-only rendering of the whole sequence, e.g. `⌃→`.
    public var label: String {
        strokes.map(\.label).joined(separator: " ")
    }
}

private func combo(_ modifiers: [Modifier], _ usage: UInt8) -> Stroke {
    Stroke(modifiers: Set(modifiers), usage: usage)
}

public enum ActionLibrary {
    /// Usage codes for the few keys referenced repeatedly.
    private enum Key {
        static let up: UInt8 = 0x52
        static let down: UInt8 = 0x51
        static let left: UInt8 = 0x50
        static let right: UInt8 = 0x4F
        static let tab: UInt8 = 0x2B
        static let space: UInt8 = 0x2C
        static let esc: UInt8 = 0x29
        static let grave: UInt8 = 0x35
        static let f4: UInt8 = 0x3D
        static let f11: UInt8 = 0x44
    }

    public static let all: [ActionPreset] = windows + spaces + system + editing

    // MARK: - Windows and app switching (no software needed)

    public static let windows: [ActionPreset] = [
        ActionPreset("mission-control", "Mission Control", "Windows",
                     [combo([.control], Key.up)]),
        ActionPreset("app-windows", "App windows", "Windows",
                     [combo([.control], Key.down)]),
        ActionPreset("show-desktop", "Show desktop", "Windows",
                     [combo([], Key.f11)]),
        ActionPreset("launchpad", "Launchpad", "Windows",
                     [combo([], Key.f4)]),
        ActionPreset("app-switcher", "Switch app", "Windows",
                     [combo([.command], Key.tab)]),
        ActionPreset("same-app-windows", "Next window of this app", "Windows",
                     [combo([.command], Key.grave)]),
        ActionPreset("close-window", "Close window", "Windows",
                     [combo([.command], 0x1A)]),  // ⌘W
        ActionPreset("fullscreen", "Full screen", "Windows",
                     [combo([.control, .command], 0x09)]),  // ⌃⌘F
    ]

    // MARK: - Spaces (Spaces are plain ⌃← / ⌃→)

    public static let spaces: [ActionPreset] = [
        ActionPreset("space-left", "Space left", "Spaces",
                     [combo([.control], Key.left)]),
        ActionPreset("space-right", "Space right", "Spaces",
                     [combo([.control], Key.right)]),
    ]

    // MARK: - System

    public static let system: [ActionPreset] = [
        ActionPreset("spotlight", "Spotlight", "System",
                     [combo([.command], Key.space)]),
        ActionPreset("emoji", "Emoji & symbols", "System",
                     [combo([.control, .command], Key.space)]),
        ActionPreset("screenshot-area", "Screenshot (area)", "System",
                     [combo([.command, .shift], 0x21)]),  // ⌘⇧4
        ActionPreset("screenshot-screen", "Screenshot (screen)", "System",
                     [combo([.command, .shift], 0x20)]),  // ⌘⇧3
        ActionPreset("lock-screen", "Lock screen", "System",
                     [combo([.control, .command], 0x14)]),  // ⌃⌘Q
        ActionPreset("force-quit", "Force quit…", "System",
                     [combo([.option, .command], Key.esc)]),
    ]

    // MARK: - Editing (works in almost every app)

    public static let editing: [ActionPreset] = [
        ActionPreset("copy", "Copy", "Editing", [combo([.command], 0x06)]),
        ActionPreset("paste", "Paste", "Editing", [combo([.command], 0x19)]),
        ActionPreset("cut", "Cut", "Editing", [combo([.command], 0x1B)]),
        ActionPreset("undo", "Undo", "Editing", [combo([.command], 0x1D)]),
        ActionPreset("redo", "Redo", "Editing",
                     [combo([.command, .shift], 0x1D)]),
        ActionPreset("select-all", "Select all", "Editing", [combo([.command], 0x04)]),
        ActionPreset("save", "Save", "Editing", [combo([.command], 0x16)]),
        ActionPreset("find", "Find", "Editing", [combo([.command], 0x09)]),
        ActionPreset("new-tab", "New tab", "Editing", [combo([.command], 0x17)]),
        ActionPreset("reopen-tab", "Reopen tab", "Editing",
                     [combo([.command, .shift], 0x17)]),
    ]

    public static var categories: [String] {
        var seen: [String] = []
        for preset in all where !seen.contains(preset.category) {
            seen.append(preset.category)
        }
        return seen
    }

    public static func presets(in category: String) -> [ActionPreset] {
        all.filter { $0.category == category }
    }

    /// Suggestions for actions the firmware cannot express, minted as a free trigger
    /// combo the user can bind in Shortcuts.app.
    public static func suggestedTriggers() -> [ActionPreset] {
        // ⌃⌥⌘ + letter: nothing in macOS claims these by default.
        [("⌃⌥⌘C", UInt8(0x06)), ("⌃⌥⌘H", UInt8(0x0B)), ("⌃⌥⌘M", UInt8(0x10)),
         ("⌃⌥⌘T", UInt8(0x17))]
            .map { name, usage in
                ActionPreset("trigger-" + name, name, "Needs Shortcuts.app",
                             [combo([.control, .option, .command], usage)],
                             kind: .requiresShortcut)
            }
    }
}
