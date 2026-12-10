import AppKit
import Foundation
import MacroPadKit

struct LogEntry: Identifiable, Sendable {
    enum Kind: Sendable { case info, sent, error }

    let id = UUID()
    let kind: Kind
    let text: String
    let timestamp = Date()
}

/// Observable app state: layout, selection, device presence, and the frame log.
@MainActor
final class StudioModel: ObservableObject {
    @Published var layout: Layout = LayoutStore.load()
    @Published var selection: ControlID = .key1
    @Published var connected = false
    @Published var busy = false
    @Published var log: [LogEntry] = []
    @Published var learning = false
    @Published var learned: Action?
    @Published var inputMonitoringGranted = HIDInputReader.inputMonitoringGranted
    @Published var waitingForPermission = false
    private var permissionTimer: Timer?
    private var connectionTimer: Timer?

    private var reader: HIDInputReader?

    init() {
        append(.info, "Ready. Layout file: \(LayoutStore.fileURL.path)")
        refreshConnection()
        // The pad is very often plugged in *after* the app is opened; nothing else would
        // notice, and Apply would stay disabled with a misleading "connect the pad" hint.
        connectionTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshConnection() }
        }
        if layout.slots.isEmpty {
            append(.info, "No saved layout yet — pick a control and program it.")
        }
    }

    // MARK: - Device

    func refreshConnection() {
        Task { [weak self] in
            let present = await Task.detached { MacroPadDevice.isConnected() }.value
            guard let self else { return }
            if present != self.connected {
                self.append(.info, present ? "Pad connected." : "Pad disconnected.")
            }
            self.connected = present
        }
    }

    func apply(_ control: ControlID, action: Action) async {
        guard action.isAssigned else {
            append(.error, "\(control.title): nothing to send yet.")
            return
        }
        do {
            let reports = try AssignmentWriter.frames(for: action, control: control)
            busy = true
            defer { busy = false }
            let sent = try await Task.detached { () -> Int in
                let device = try MacroPadDevice()
                return try device.write(reports)
            }.value
            for (index, report) in reports.enumerated() {
                append(.sent, "\(control.title) \(index + 1)/\(reports.count): \(report.hex)")
            }
            layout[control] = action
            persist()
            append(.info, "\(control.title) → \(action.summary): \(sent) report(s) written to flash.")
        } catch {
            append(.error, "\(control.title): \(error.localizedDescription)")
        }
    }

    func applyAll() async {
        let pending = ControlID.allCases.filter { layout[$0].isAssigned }
        guard !pending.isEmpty else {
            append(.info, "Nothing assigned yet.")
            return
        }
        for control in pending {
            await apply(control, action: layout[control])
        }
    }

    func setLED(_ mode: Int) async {
        do {
            let reports = try Frames.led(mode: mode)
            for (index, report) in reports.enumerated() {
                append(.sent, "LED \(index + 1)/\(reports.count): \(report.hex)")
            }
            busy = true
            defer { busy = false }
            _ = try await Task.detached { () -> Int in
                let device = try MacroPadDevice()
                return try device.write(reports)
            }.value
            layout.ledMode = mode
            persist()
            append(.info, "Backlight preset \(mode) applied.")
        } catch {
            append(.error, "LED: \(error.localizedDescription)")
        }
    }

    // MARK: - Learn what a control actually sends

    func toggleLearning() {
        if learning { stopLearning() } else { startLearning() }
    }

    func refreshInputMonitoring() {
        inputMonitoringGranted = HIDInputReader.inputMonitoringGranted
        if inputMonitoringGranted {
            PermissionDragHelper.shared.hide()
        }
    }

    /// TCC grants often apply without a relaunch, but the app has to notice. Poll while
    /// the user is in the settings pane and start listening the moment it flips on.
    private func waitForPermissionThenLearn() {
        guard permissionTimer == nil else { return }
        waitingForPermission = true
        // The timer fires on the main run loop, so hop back onto the main actor
        // without sending the non-Sendable Timer across an isolation boundary.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.refreshInputMonitoring()
                guard self.inputMonitoringGranted else { return }
                self.permissionTimer?.invalidate()
                self.permissionTimer = nil
                self.waitingForPermission = false
                self.append(.info, "Input Monitoring granted — starting Learn.")
                PermissionDragHelper.shared.hide()
                self.startLearning()
            }
        }
    }

    /// Ask macOS the moment the window appears. The prompt is also what creates the app's
    /// row in the Input Monitoring pane — that pane cannot be populated by dragging, so
    /// without this the user has nothing to tick.
    func registerForInputMonitoring() {
        if HIDInputReader.inputMonitoringGranted {
            inputMonitoringGranted = true
            return
        }
        _ = HIDInputReader.requestInputMonitoring()
        inputMonitoringGranted = HIDInputReader.inputMonitoringGranted
        append(inputMonitoringGranted ? .info : .error,
               inputMonitoringGranted
               ? "Input Monitoring granted."
               : "Input Monitoring not granted yet — press Grant access… in the banner.")
    }

    /// Ask macOS for Input Monitoring. The very first call is what puts the app in the
    /// pane's list — that pane takes no drag and drop, so this is the only route that
    /// does not start with browsing for the bundle by hand.
    func requestInputMonitoringAccess() {
        let granted = HIDInputReader.requestInputMonitoring()
        inputMonitoringGranted = granted
        if granted {
            append(.info, "Input Monitoring already granted.")
            return
        }
        append(.info, "Asked macOS for Input Monitoring — enable MacroPad Studio in the "
            + "pane that follows.")
        openInputMonitoringSettings()
        waitForPermissionThenLearn()
    }

    func openInputMonitoringSettings() {
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"
        if let url = URL(string: pane) {
            NSWorkspace.shared.open(url)
        }
        // Put something draggable next to the pane: the list accepts an app dropped on
        // it, but the bundle is buried in a build directory.
        PermissionDragHelper.shared.show()
    }

    func toggleDragHelper() {
        PermissionDragHelper.shared.toggle()
    }

    func startLearning() {
        refreshInputMonitoring()
        if !inputMonitoringGranted {
            inputMonitoringGranted = HIDInputReader.requestInputMonitoring()
        }
        if !inputMonitoringGranted {
            append(.error, "Input Monitoring is off for MacroPad Studio. Tick it in "
                + "System Settings → Privacy & Security → Input Monitoring; "
                + "Learn starts by itself once it flips on. (Accessibility is a "
                + "different permission.)")
            openInputMonitoringSettings()
            waitForPermissionThenLearn()
            return
        }
        if reader == nil {
            reader = HIDInputReader { [weak self] capture in
                // The manager is scheduled on the main run loop, but never assume it:
                // assumeIsolated would hard-trap if IOKit ever delivered elsewhere.
                let deliver: @MainActor () -> Void = { self?.handle(capture) }
                if Thread.isMainThread {
                    MainActor.assumeIsolated { deliver() }
                } else {
                    DispatchQueue.main.async { MainActor.assumeIsolated { deliver() } }
                }
            }
        }
        guard let reader else {
            append(.error, "Could not create the HID listener.")
            return
        }
        if !reader.isRunning {
            do {
                try reader.start()
            } catch {
                append(.error, error.localizedDescription)
                return
            }
        }
        learning = true
        append(.info, "Learn mode: press a key on the pad now.")
    }

    /// Keeps the reader alive on purpose — releasing it here used to free the object
    /// while IOKit was still inside its callback, which crashed the app.
    func stopLearning() {
        learning = false
        reader?.stop()
    }

    func handle(_ capture: HIDInputReader.Capture) {
        guard learning else { return }

        let usage = UInt8(truncatingIfNeeded: capture.usage)
        let action: Action
        switch capture.kind {
        case .key:
            action = .keyboard([Stroke(modifiers: capture.modifiers, usage: usage)])
        case .media:
            guard let mediaCode = UInt8(exactly: capture.usage),
                  let media = MediaAction(rawValue: mediaCode) else {
                append(.error, "Unrecognised media code 0x\(String(capture.usage, radix: 16)).")
                return
            }
            action = .media(media)
        case .mouseButton:
            let button: MouseButton? = switch capture.usage {
            case 1: .left
            case 2: .right
            case 3: .middle
            default: nil
            }
            action = .mouse(button: button, wheel: nil, modifiers: capture.modifiers)
        case .wheel:
            action = .mouse(button: nil, wheel: capture.direction > 0 ? .up : .down,
                            modifiers: capture.modifiers)
        }
        // A report can deliver more values before the reader closes. Keep the first action.
        learning = false
        learned = action
        append(.info, "Learned: \(action.summary)")
        // Stop off the callback stack: closing the manager from inside its own
        // input callback is what crashed the first build.
        Task { @MainActor in
            if !self.learning {
                self.reader?.stop()
            }
        }
    }

    // MARK: - Persistence

    func persist() {
        do {
            try LayoutStore.save(layout)
        } catch {
            append(.error, "Could not save layout: \(error.localizedDescription)")
        }
    }

    func reloadLayout() {
        layout = LayoutStore.load()
        append(.info, "Layout reloaded from disk.")
    }

    // MARK: - Log

    func append(_ kind: LogEntry.Kind, _ text: String) {
        log.append(LogEntry(kind: kind, text: text))
        if log.count > 500 { log.removeFirst(log.count - 500) }
    }
}
