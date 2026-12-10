import MacroPadKit
import SwiftUI

enum EditorKind: String, CaseIterable, Identifiable {
    case keyboard, media, mouse

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keyboard: return "Keystrokes"
        case .media: return "Media"
        case .mouse: return "Mouse"
        }
    }
}

/// Staged edit for one control; nothing reaches the pad until Apply.
struct DraftAction {
    var kind: EditorKind = .keyboard
    var strokes: [Stroke] = [Stroke(usage: 0x28)]
    var media: MediaAction = .mute
    var mouseButton: MouseButton?
    var wheel: WheelDirection?
    var modifiers: Set<Modifier> = []
    /// True when the control had no assignment: the default Return is a starting point,
    /// not an edit, and must not arm the Apply button on its own.
    var startedEmpty = false

    init() {}

    init(from action: Action) {
        switch action {
        case .keyboard(let strokes):
            kind = .keyboard
            if !strokes.isEmpty { self.strokes = strokes }
        case .media(let media):
            kind = .media
            self.media = media
        case .mouse(let button, let wheel, let modifiers):
            kind = .mouse
            mouseButton = button
            self.wheel = wheel
            self.modifiers = modifiers
        case .unassigned:
            kind = .keyboard
            startedEmpty = true
        }
    }

    /// Something the user actually chose.
    var isMeaningful: Bool {
        guard startedEmpty else { return true }
        return kind != .keyboard
            || strokes != [Stroke(usage: 0x28)]
            || !modifiers.isEmpty
    }

    var action: Action {
        switch kind {
        case .keyboard:
            return .keyboard(Array(strokes.prefix(Frames.maxMacroStrokes)))
        case .media:
            return .media(media)
        case .mouse:
            return .mouse(button: mouseButton, wheel: wheel, modifiers: modifiers)
        }
    }
}

extension ControlID {
    /// Where the control sits on the physical pad, as shown under the inspector heading.
    var position: String {
        switch self {
        case .key1: return "Top row, left"
        case .key2: return "Top row, middle"
        case .key3: return "Top row, right"
        case .key4: return "Bottom row, left"
        case .key5: return "Bottom row, middle"
        case .key6: return "Bottom row, right"
        case .knobLeft: return "Knob, turn left"
        case .knobPress: return "Knob, press"
        case .knobRight: return "Knob, turn right"
        }
    }
}

struct InspectorView: View {
    @EnvironmentObject private var model: StudioModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft = DraftAction()
    @State private var selectedStroke = 0
    @State private var confirmingApply = false
    @Namespace private var kindNS

    private var control: ControlID { model.selection }
    private var stored: Action { model.layout[control] }
    private var hasChanges: Bool { draft.action != stored }

    private var reportCount: Int {
        (try? AssignmentWriter.frames(for: draft.action, control: control).count) ?? 0
    }

    private static let commonActionIDs = [
        "copy", "paste", "undo", "spotlight",
        "mission-control", "app-windows", "screenshot-area", "lock-screen",
    ]

    private var commonActions: [ActionPreset] {
        Self.commonActionIDs.compactMap { id in
            ActionLibrary.all.first { $0.id == id }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    kindPicker
                    permissionBanner
                    switch draft.kind {
                    case .keyboard: keyboardEditor
                    case .media: mediaEditor
                    case .mouse: mouseEditor
                    }
                    if draft.kind == .keyboard { commonActionsGrid }
                }
                .padding(22)
            }

            Divider().overlay(Palette.border)
            footer
        }
        .background(Palette.panel)
        .confirmationDialog("Write to \(control.title)?",
                            isPresented: $confirmingApply, titleVisibility: .visible) {
            Button("Write \(draft.action.summary)", role: .destructive) {
                Task { await model.apply(control, action: draft.action) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This goes into the pad's flash. The config channel is write-only, so "
                 + "whatever is on \(control.title) now cannot be read back — it is gone.")
        }
        .onChange(of: model.selection, initial: true) { _, newValue in
            draft = DraftAction(from: model.layout[newValue])
            selectedStroke = 0
            model.refreshInputMonitoring()
        }
        .onChange(of: model.learned) { _, newValue in
            guard let newValue else { return }
            draft = DraftAction(from: newValue)
            selectedStroke = 0
            model.learned = nil
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(control.title).font(.system(size: 22, weight: .semibold))
                Text(control.position).font(.callout).foregroundStyle(Palette.textSecondary)
            }
            Spacer()
            Button {
                model.toggleLearning()
            } label: {
                Label(model.learning ? "Stop" : "Learn",
                      systemImage: model.learning ? "stop.fill" : "record.circle")
                    .labelStyle(.titleAndIcon)
            }
            .studioButton(model.learning ? .destructive : .secondary, size: .small)
            .help("Press a key on the pad and let the app read what it sends")

            Button {
                draft = DraftAction(from: stored)
                selectedStroke = 0
            } label: {
                Label("Clear", systemImage: "arrow.uturn.backward").labelStyle(.titleAndIcon)
            }
            .studioButton(.secondary, size: .small)
            .disabled(!hasChanges)
            .help("Discard this edit and show what the pad was last given")
        }
    }

    /// Segmented switch with a pill that slides between segments, instead of three flat buttons.
    private var kindPicker: some View {
        HStack(spacing: 2) {
            ForEach(EditorKind.allCases) { kind in
                let isOn = draft.kind == kind
                Button {
                    withAnimation(reduceMotion ? nil : Motion.hover) { draft.kind = kind }
                } label: {
                    Text(kind.title)
                        .font(.system(size: 13, weight: isOn ? .semibold : .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .foregroundStyle(isOn ? Color.white : Palette.textSecondary)
                        .background {
                            if isOn {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.white.opacity(0.11))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                                    )
                                    .matchedGeometryEffect(id: "kindPill", in: kindNS)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .card(radius: 10, fill: Color.black.opacity(0.22), stroke: Palette.border)
    }

    @ViewBuilder
    private var permissionBanner: some View {
        if !model.inputMonitoringGranted {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(model.waitingForPermission
                     ? "Waiting for the Input Monitoring toggle…"
                     : "Learn needs Input Monitoring (not Accessibility).")
                    .font(.caption)
                Button("Grant access…") { model.requestInputMonitoringAccess() }
                    .studioButton(.quiet, size: .small)
                    .font(.caption)
                    .help("Ask macOS to list MacroPad Studio — that pane has no drag and drop")
                Button("Drag me…") { model.openInputMonitoringSettings() }
                    .studioButton(.quiet, size: .small)
                    .font(.caption)
                    .help("Opens the pane and parks a draggable app icon beside it")
                Spacer()
            }
            .padding(10)
            .card(radius: 10, fill: Color.orange.opacity(0.10), stroke: Color.orange.opacity(0.35))
        }
    }

    // MARK: - Keyboard

    private var keyboardEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Keystrokes",
                          hint: "Up to \(Frames.maxMacroStrokes), played in order")

            ForEach(draft.strokes.indices, id: \.self) { index in
                strokeRow(index)
            }

            Button {
                guard draft.strokes.count < Frames.maxMacroStrokes else { return }
                draft.strokes.append(Stroke(usage: 0x28))
                selectedStroke = draft.strokes.count - 1
            } label: {
                Label("Add keystroke", systemImage: "plus")
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            .dashedAddButton(radius: 9)
            .disabled(draft.strokes.count >= Frames.maxMacroStrokes)

            modifierGrid
        }
    }

    private func strokeRow(_ index: Int) -> some View {
        let stroke = draft.strokes[index]
        return HStack(spacing: 8) {
            Text("\(index + 1)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(Palette.textTertiary)
                .frame(width: 14)

            ForEach(Modifier.displayOrder.filter { stroke.modifiers.contains($0) }, id: \.self) { modifier in
                Chip(text: modifier.symbol, highlighted: true)
            }

            Menu {
                keyMenu
            } label: {
                Chip(text: keyLabel(stroke.usage))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Spacer(minLength: 0)

            if draft.strokes.count > 1 {
                Button {
                    draft.strokes.remove(at: index)
                    selectedStroke = max(0, min(selectedStroke, draft.strokes.count - 1))
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                }
                .iconGhostButton()
                .help("Remove this keystroke")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .card(radius: 10,
              fill: selectedStroke == index ? Palette.tile : Palette.card.opacity(0.9),
              stroke: selectedStroke == index ? Color.white.opacity(0.13) : Palette.border,
              lineWidth: 1)
        .overlay(alignment: .leading) {
            if selectedStroke == index {
                Capsule()
                    .fill(Palette.accent)
                    .frame(width: 3, height: 18)
                    .padding(.leading, 5)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { selectedStroke = index }
        .animation(reduceMotion ? nil : Motion.hover, value: selectedStroke)
    }

    @ViewBuilder
    private var keyMenu: some View {
        Section("Held modifier carrier") {
            Button("Print Screen (keeps ⌘ held)") {
                setUsage(KeyCatalog.carrierKey.usage)
            }
            Button("No key") { setUsage(0) }
        }
        ForEach(KeyCatalog.groups, id: \.self) { group in
            Section(group) {
                ForEach(KeyCatalog.keys(in: group)) { key in
                    Button(key.label) { setUsage(key.usage) }
                }
            }
        }
    }

    private func setUsage(_ usage: UInt8) {
        guard draft.strokes.indices.contains(selectedStroke) else { return }
        draft.strokes[selectedStroke].usage = usage
    }

    private func keyLabel(_ usage: UInt8) -> String {
        if usage == 0 { return "No key" }
        return KeyCatalog.definition(usage: usage)?.label ?? String(format: "0x%02X", usage)
    }

    private var modifierGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Modifiers", hint: "Left and right are sent separately")

            modifierRow(label: "Left", modifiers: [.control, .option, .shift, .command])
            modifierRow(label: "Right",
                        modifiers: [.rightControl, .rightOption, .rightShift, .rightCommand])

            if let usage = draft.strokes[safe: selectedStroke]?.usage, usage == 0,
               let stroke = draft.strokes[safe: selectedStroke], !stroke.modifiers.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle").font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                    Text("The firmware only holds a modifier with a key. Print Screen is the carrier.")
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                    Button("Use it") { setUsage(KeyCatalog.carrierKey.usage) }
                        .studioButton(.quiet, size: .small)
                        .font(.caption)
                }
            }
        }
    }

    private func modifierRow(label: String, modifiers: [Modifier]) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 38, alignment: .leading)
            ForEach(modifiers, id: \.self) { modifier in
                Button {
                    toggleModifier(modifier)
                } label: {
                    Text(modifier.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isActive(modifier) ? Color.white : Color.white.opacity(0.82))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                }
                .studioTile(selected: isActive(modifier), radius: 7)
                .help(modifier.name)
            }
        }
    }

    private func isActive(_ modifier: Modifier) -> Bool {
        draft.strokes[safe: selectedStroke]?.modifiers.contains(modifier) ?? false
    }

    private func toggleModifier(_ modifier: Modifier) {
        guard draft.strokes.indices.contains(selectedStroke) else { return }
        var set = draft.strokes[selectedStroke].modifiers
        if set.contains(modifier) {
            set.remove(modifier)
        } else {
            set.remove(Self.opposite(of: modifier))
            set.insert(modifier)
        }
        draft.strokes[selectedStroke].modifiers = set
    }

    private static func opposite(of modifier: Modifier) -> Modifier {
        switch modifier {
        case .control: return .rightControl
        case .rightControl: return .control
        case .option: return .rightOption
        case .rightOption: return .option
        case .shift: return .rightShift
        case .rightShift: return .shift
        case .command: return .rightCommand
        case .rightCommand: return .command
        }
    }

    // MARK: - Media and mouse

    private var mediaEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Media keys work in every app, with nothing running.")
                .font(.caption)
                .foregroundStyle(Palette.textSecondary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                                GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(MediaAction.allCases, id: \.self) { action in
                    Button {
                        draft.media = action
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: action.symbol)
                                .foregroundStyle(Palette.textSecondary)
                            Text(action.label).font(.system(size: 13))
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .foregroundStyle(draft.media == action ? Color.white : Color.white.opacity(0.85))
                    }
                    .studioTile(selected: draft.media == action)
                }
            }
        }
    }

    private var mouseEditor: some View {
        VStack(alignment: .leading, spacing: 14) {
            selectRow("Button") {
                StudioSelect(options: [MouseButton?.none] + MouseButton.allCases.map { .some($0) },
                             title: { $0?.label ?? "None" },
                             selection: $draft.mouseButton)
            }
            selectRow("Wheel") {
                StudioSelect(options: [WheelDirection?.none] + WheelDirection.allCases.map { .some($0) },
                             title: { $0?.label ?? "None" },
                             selection: $draft.wheel)
            }
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Hold", hint: "Sent together with the button")
                modifierRow(label: "Left", modifiers: [.control, .option, .shift, .command])
            }
        }
    }

    private func selectRow<Content: View>(_ label: String,
                                          @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 58, alignment: .leading)
            content()
        }
    }

    // MARK: - Common actions

    private var commonActionsGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Common Mac actions")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                                GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(commonActions) { preset in
                    Button {
                        draft.kind = .keyboard
                        draft.strokes = preset.strokes
                        selectedStroke = 0
                    } label: {
                        HStack(spacing: 8) {
                            Text(preset.name).font(.system(size: 13)).lineLimit(1)
                            Spacer(minLength: 0)
                            Text(preset.label)
                                .font(.system(size: 11))
                                .foregroundStyle(Palette.textSecondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .foregroundStyle(Color.white.opacity(0.9))
                    }
                    .studioTile()
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Sends").font(.callout).foregroundStyle(Palette.textSecondary)
                Text(draft.action.isAssigned ? draft.action.summary : "nothing yet")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text("\(reportCount) HID report\(reportCount == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
            HStack(spacing: 10) {
                Button {
                    draft = DraftAction(from: stored)
                    selectedStroke = 0
                } label: {
                    Label("Discard", systemImage: "arrow.uturn.backward").labelStyle(.titleAndIcon)
                }
                .studioButton(.secondary, size: .large)
                .disabled(!hasChanges)

                Button {
                    confirmingApply = true
                } label: {
                    HStack(spacing: 8) {
                        if model.busy {
                            ProgressView().controlSize(.small).tint(.white)
                        }
                        Text(model.busy ? "Writing…" : "Apply to pad")
                        Spacer(minLength: 0)
                        KeyCap(text: "⌘⏎")
                    }
                    .frame(maxWidth: .infinity)
                }
                .studioButton(.primary, size: .large, fullWidth: true)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!model.connected || model.busy || !draft.action.isAssigned
                          || !draft.isMeaningful)
                .help("Write this assignment to the pad's flash (⌘⏎)")
            }
            if !model.connected {
                Text("Connect the pad to write changes.")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(18)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
