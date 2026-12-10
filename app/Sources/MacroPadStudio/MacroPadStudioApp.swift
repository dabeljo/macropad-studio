import SwiftUI

@main
struct MacroPadStudioApp: App {
    @StateObject private var model = StudioModel()

    var body: some Scene {
        WindowGroup("MacroPad Studio") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 940, minHeight: 640)
        }
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Device") {
                Button("Refresh connection") { model.refreshConnection() }
                    .keyboardShortcut("r")
                Button("Reload layout from disk") { model.reloadLayout() }
                Divider()
                Button("Show Drag Helper") { model.toggleDragHelper() }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                Divider()
                Button("Reveal App in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }
    }
}
