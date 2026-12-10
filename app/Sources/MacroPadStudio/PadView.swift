import MacroPadKit
import SwiftUI

/// The pad drawn as an object: two rows of keys and the knob, then one card per knob action.
struct PadView: View {
    @EnvironmentObject private var model: StudioModel
    var identify: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your pad")
                    .font(.system(size: 26, weight: .semibold))
                Text(identify ? "Use Learn to see what a key or knob action sends."
                              : "Select a key or the knob to change what it does.")
                    .foregroundStyle(Palette.textSecondary)
            }

            deviceCard

            HStack(spacing: 14) {
                KnobActionCard(control: .knobLeft, icon: "arrow.counterclockwise",
                               title: "Turn left", identify: identify)
                KnobActionCard(control: .knobPress, icon: "circle.fill",
                               title: "Press", identify: identify)
                KnobActionCard(control: .knobRight, icon: "arrow.clockwise",
                               title: "Turn right", identify: identify)
            }

            Spacer(minLength: 0)

            Text("Settings are stored on the pad itself, so they work on any computer "
                 + "without this app running.")
                .font(.callout)
                .foregroundStyle(Palette.textTertiary)
        }
        .padding(28)
    }

    /// The case: a milled block. Vertical gradient, hairline highlight along the top edge,
    /// and a cast shadow, so the keys have something to sit in.
    private var deviceCard: some View {
        HStack(spacing: 26) {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    KeyTile(control: .key1, identify: identify)
                    KeyTile(control: .key2, identify: identify)
                    KeyTile(control: .key3, identify: identify)
                }
                HStack(spacing: 14) {
                    KeyTile(control: .key4, identify: identify)
                    KeyTile(control: .key5, identify: identify)
                    KeyTile(control: .key6, identify: identify)
                }
            }
            KnobCluster()
        }
        .padding(24)
        .background(caseShape.fill(Palette.caseBody))
        .overlay(
            caseShape.strokeBorder(
                LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0.02)],
                               startPoint: .top, endPoint: .bottom),
                lineWidth: 1
            )
        )
        // Recessed lip: the case drops away at its own edge.
        .overlay(
            caseShape
                .strokeBorder(Color.black.opacity(0.45), lineWidth: 1)
                .padding(1)
                .blur(radius: 1.5)
        )
        .shadow(color: .black.opacity(0.45), radius: 22, y: 12)
        .overlay(alignment: .topLeading) { Screw().padding(10) }
        .overlay(alignment: .topTrailing) { Screw().padding(10) }
        .overlay(alignment: .bottomLeading) { Screw().padding(10) }
        .overlay(alignment: .bottomTrailing) { Screw().padding(10) }
    }

    private var caseShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
    }
}

// MARK: - Keys

struct KeyTile: View {
    @EnvironmentObject private var model: StudioModel
    let control: ControlID
    let identify: Bool

    private var action: Action { model.layout[control] }
    private var isSelected: Bool { model.selection == control }

    var body: some View {
        Button {
            model.selection = control
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                if identify {
                    Text("\(control.number)")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .foregroundStyle(Palette.accentBright)
                } else {
                    Text("\(control.number)")
                        .font(.callout)
                        .foregroundStyle(Palette.textTertiary)
                    Spacer(minLength: 0)
                    Text(action.isAssigned ? action.summary : "Not set")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(action.isAssigned ? Color.primary : Palette.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            }
            .padding(14)
            .frame(width: 156, height: 156, alignment: .leading)
        }
        .keyCap(selected: isSelected, unassigned: !action.isAssigned)
        .accessibilityLabel("\(control.title): \(action.summary)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Knob

struct KnobCluster: View {
    @EnvironmentObject private var model: StudioModel

    private var isSelected: Bool { model.selection == .knobPress }

    var body: some View {
        VStack(spacing: 14) {
            Button {
                model.selection = .knobPress
            } label: {
                KnobCap(selected: isSelected, size: 136)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Knob press")
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)

            HStack(spacing: 10) {
                KnobTurnButton(control: .knobLeft, systemImage: "arrow.counterclockwise")
                KnobTurnButton(control: .knobRight, systemImage: "arrow.clockwise")
            }
        }
        .frame(width: 136)
    }
}

private struct KnobTurnButton: View {
    @EnvironmentObject private var model: StudioModel
    let control: ControlID
    let systemImage: String

    private var isSelected: Bool { model.selection == control }

    var body: some View {
        Button {
            model.selection = control
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.72))
                .frame(width: 48, height: 42)
        }
        .studioTile(selected: isSelected, radius: 9, fillsWidth: false)
        .help(control.title)
    }
}

private struct KnobActionCard: View {
    @EnvironmentObject private var model: StudioModel
    let control: ControlID
    let icon: String
    let title: String
    let identify: Bool

    private var action: Action { model.layout[control] }
    private var isSelected: Bool { model.selection == control }

    var body: some View {
        Button {
            model.selection = control
        } label: {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(isSelected ? Palette.accentBright : Palette.textSecondary)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                    if identify {
                        Text("\(control.number)")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.accentBright)
                    } else {
                        Text(action.isAssigned ? action.summary : "Not set")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(action.isAssigned ? Color.primary : Palette.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Color.white.opacity(0.92))
        }
        .studioTile(selected: isSelected, radius: 12)
        .accessibilityLabel(identify ? "\(title), control \(control.number)"
                                     : "\(title): \(action.summary)")
    }
}
