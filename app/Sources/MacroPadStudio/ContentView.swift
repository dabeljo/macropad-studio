import MacroPadKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: StudioModel
    @State private var showConsole = true
    @State private var identify = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Palette.border)
            HStack(spacing: 0) {
                PadView(identify: identify)
                Divider().overlay(Palette.border)
                InspectorView()
                    .frame(width: 500)
            }
            Divider().overlay(Palette.border)
            ConsoleBar(isExpanded: $showConsole)
        }
        .background(Palette.background)
        .frame(minWidth: 1180, minHeight: 720)
        .onAppear {
            model.refreshConnection()
            model.registerForInputMonitoring()
            // Debug hook, so the helper's placement can be checked without a click.
            if ProcessInfo.processInfo.environment["MACROPAD_DRAG_HELPER"] == "1" {
                PermissionDragHelper.shared.show()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            HStack(spacing: 11) {
                if let icon = AppIcon.image {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 30, height: 30)
                        .accessibilityHidden(true)
                }
                Text("MacroPad Studio")
                    .font(.system(size: 16, weight: .semibold))
            }
            StatusPill(connected: model.connected,
                       detail: model.connected ? "6 keys + knob" : "")
            Spacer()
            Button {
                identify.toggle()
            } label: {
                Label(identify ? "Hide control IDs" : "Show control IDs",
                      systemImage: identify ? "checkmark" : "scope")
                    .labelStyle(.titleAndIcon)
            }
            .studioButton(identify ? .primary : .secondary, size: .small)
            .help("Show the numbers for the six keys and three knob controls")

            Button {
                showConsole.toggle()
            } label: {
                Label(showConsole ? "Hide console" : "Show console",
                      systemImage: showConsole ? "chevron.down" : "chevron.up")
                    .labelStyle(.titleAndIcon)
            }
            .studioButton(.secondary, size: .small)
        }
        // The window keeps its own title-bar strip for the traffic lights, so this row
        // starts below them and runs to the left edge — 28 pt lines the icon and name up
        // with "Your pad" below it instead of leaving a gap that means nothing.
        .padding(.leading, 28)
        .padding(.trailing, 20)
        .padding(.vertical, 8)
        .background(Palette.panel)
    }
}

/// The bundle's own icon, so the header shows the same mark as the Dock.
@MainActor
private enum AppIcon {
    static let image: NSImage? = NSApplication.shared.applicationIconImage
}
