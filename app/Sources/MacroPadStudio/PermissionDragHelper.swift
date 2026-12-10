import AppKit
import SwiftUI

/// The floating "drag me" helper: a panel holding the app's icon, which is a real file
/// drag of the bundle. Privacy lists accept an app dropped onto them, but the bundle
/// lives in a build directory, so this puts something draggable next to the pane.
@MainActor
final class PermissionDragHelper {
    static let shared = PermissionDragHelper()

    private var panel: NSPanel?

    var isVisible: Bool { panel?.isVisible ?? false }

    func show() {
        let panel = panel ?? makePanel()
        self.panel = panel
        panel.setFrameOrigin(origin(for: panel.frame.size))
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    func toggle() {
        isVisible ? hide() : show()
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 232, height: 272),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(
            rootView: DragHelperView { [weak self] in self?.hide() }
        )
        return panel
    }

    /// Sit hard against the Settings window when it can be found, otherwise beside our own
    /// window. `NSScreen.main` is the wrong screen on a multi-display setup, so the screen
    /// is derived from whichever window this is being parked next to.
    private func origin(for size: NSSize) -> NSPoint {
        if let settings = Self.systemSettingsFrame() {
            let screen = NSScreen.screens.first { $0.frame.intersects(settings) }
                ?? NSScreen.main
            if let frame = screen?.visibleFrame,
               let point = Self.beside(size: size, anchor: settings, in: frame) {
                return point
            }
        }

        if let window = NSApp.windows.first(where: { $0.isVisible && $0 is NSPanel == false }),
           let frame = (window.screen ?? NSScreen.main)?.visibleFrame {
            if let point = Self.beside(size: size, anchor: window.frame, in: frame) {
                return point
            }
        }

        let frame = NSScreen.main?.visibleFrame ?? .zero
        return NSPoint(x: frame.maxX - size.width - 24, y: frame.midY - size.height / 2)
    }

    /// Right of the anchor when it fits, else left, top-aligned with it.
    private static func beside(size: NSSize, anchor: NSRect, in frame: NSRect) -> NSPoint? {
        let gap: CGFloat = 18
        let right = anchor.maxX + gap
        if right + size.width <= frame.maxX {
            return NSPoint(x: right, y: min(anchor.maxY, frame.maxY) - size.height)
        }
        let left = anchor.minX - gap - size.width
        if left >= frame.minX {
            return NSPoint(x: left, y: min(anchor.maxY, frame.maxY) - size.height)
        }
        return nil
    }

    /// Bundle identifier first: the window title and the app name are localised, so
    /// matching "System Settings" silently fails on a German or French Mac.
    private static func isSystemSettings(_ window: [String: Any]) -> Bool {
        if let pid = window[kCGWindowOwnerPID as String] as? pid_t,
           NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
               == "com.apple.systempreferences" {
            return true
        }
        return (window[kCGWindowOwnerName as String] as? String) == "System Settings"
    }

    /// Finds the on-screen System Settings window. Returns Core Graphics coordinates
    /// converted to AppKit's bottom-left origin.
    private static func systemSettingsFrame() -> NSRect? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]],
              let screen = NSScreen.main
        else { return nil }

        for window in windows {
            guard Self.isSystemSettings(window),
                  (window[kCGWindowLayer as String] as? Int) == 0,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
                  let width = bounds["Width"], let height = bounds["Height"],
                  let x = bounds["X"], let y = bounds["Y"],
                  width > 400, height > 300
            else { continue }

            // CGWindowList counts down from the top of the screen; AppKit counts up.
            let flippedY = screen.frame.maxY - y - height
            return NSRect(x: x, y: flippedY, width: width, height: height)
        }
        return nil
    }
}

private struct DragHelperView: View {
    var onClose: () -> Void

    @State private var hovering = false

    private var icon: NSImage? { NSApp.applicationIconImage }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Drag me")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                }
                .iconGhostButton()
                .help("Hide")
            }

            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 128, height: 128)
                    .scaleEffect(hovering ? 1.04 : 1)
                    .shadow(color: .black.opacity(hovering ? 0.45 : 0.3),
                            radius: hovering ? 16 : 10, y: hovering ? 8 : 5)
                    .onDrag {
                        NSItemProvider(contentsOf: Bundle.main.bundleURL) ?? NSItemProvider()
                    }
                    .onHover { inside in
                        withAnimation(Motion.hover) { hovering = inside }
                    }
                    .accessibilityLabel("MacroPad Studio, drag into the privacy list")
            }

            Text("Drop this on the Input Monitoring list")
                .font(.system(size: 11))
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 232)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Palette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}
