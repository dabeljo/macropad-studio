import SwiftUI

/// Colours, cards and chips shared by the whole window, so the app reads as one surface.
enum Palette {
    static let background = Color(nsColor: .windowBackgroundColor)
    static let panel = Color(red: 0.118, green: 0.118, blue: 0.129)
    static let card = Color(red: 0.153, green: 0.153, blue: 0.165)
    static let tile = Color(red: 0.184, green: 0.184, blue: 0.196)
    static let tileIdle = Color(red: 0.153, green: 0.153, blue: 0.165)
    static let border = Color.white.opacity(0.07)
    static let borderStrong = Color.white.opacity(0.18)
    static let textSecondary = Color.white.opacity(0.55)
    static let textTertiary = Color.white.opacity(0.38)
    static let accent = Color(red: 0.04, green: 0.52, blue: 1.0)
    static let accentBright = Color(red: 0.30, green: 0.66, blue: 1.0)
    static let accentDeep = Color(red: 0.00, green: 0.40, blue: 0.90)
    static let danger = Color(red: 0.95, green: 0.35, blue: 0.32)

    // The object, not the UI: a milled case and keycaps with a lit top face.
    static let caseBody = LinearGradient(
        colors: [Color(white: 0.152), Color(white: 0.100)],
        startPoint: .top, endPoint: .bottom
    )
    static let keyFaceTop = CapTone(rest: Color(white: 0.238), hovered: Color(white: 0.276))
    static let keyFaceBottom = CapTone(rest: Color(white: 0.124), hovered: Color(white: 0.158))
    static let keySkirt = Color(white: 0.072)

    /// The translucent "glass" ramp every control is built from: rest, hover, press.
    static func surface(_ state: ControlState) -> Color {
        switch state {
        case .rest: return Color.white.opacity(0.055)
        case .hover: return Color.white.opacity(0.105)
        case .pressed: return Color.white.opacity(0.155)
        }
    }
}

enum ControlState { case rest, hover, pressed }

/// One surface tone in the two states it is drawn in.
struct CapTone {
    let rest: Color
    let hovered: Color
}

/// One motion curve for the whole app, so hover and press feel like the same material.
enum Motion {
    static let hover = Animation.spring(response: 0.26, dampingFraction: 0.78)
    static let press = Animation.spring(response: 0.20, dampingFraction: 0.70)
}

/// A rounded panel with the hairline border every card in the design uses.
struct CardStyle: ViewModifier {
    var radius: CGFloat = 14
    var fill: Color = Palette.card
    var stroke: Color = Palette.border
    var lineWidth: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(stroke, lineWidth: lineWidth)
            )
    }
}

extension View {
    func card(radius: CGFloat = 14, fill: Color = Palette.card,
              stroke: Color = Palette.border, lineWidth: CGFloat = 1) -> some View {
        modifier(CardStyle(radius: radius, fill: fill, stroke: stroke, lineWidth: lineWidth))
    }

    /// Dashed outline used for "not set" and "add" affordances.
    func dashedCard(radius: CGFloat = 14) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Palette.borderStrong,
                              style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
    }

    /// Applies the house button style without spelling out the type at every call site.
    func studioButton(_ variant: StudioButtonKind = .secondary,
                      size: StudioButtonSize = .regular,
                      fullWidth: Bool = false) -> some View {
        buttonStyle(StudioButtonStyle(kind: variant, size: size, fullWidth: fullWidth))
    }
}

// MARK: - Buttons

enum StudioButtonKind {
    /// One per view: the action the screen exists for.
    case primary
    /// Everything else: translucent glass on the panel.
    case secondary
    /// Text-only, for inline affordances inside body copy.
    case quiet
    case destructive
}

enum StudioButtonSize {
    case small, regular, large

    var font: Font {
        switch self {
        case .small: return .system(size: 12, weight: .semibold)
        case .regular: return .system(size: 13, weight: .semibold)
        case .large: return .system(size: 14, weight: .semibold)
        }
    }

    var verticalPadding: CGFloat {
        switch self {
        case .small: return 5
        case .regular: return 8
        case .large: return 11
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .small: return 11
        case .regular: return 14
        case .large: return 17
        }
    }

    var radius: CGFloat {
        switch self {
        case .small: return 8
        case .regular: return 10
        case .large: return 11
        }
    }
}

/// Translucent, layered, spring-animated button — the app's replacement for `.bordered`.
struct StudioButtonStyle: ButtonStyle {
    var kind: StudioButtonKind = .secondary
    var size: StudioButtonSize = .regular
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        StudioButtonBody(configuration: configuration, kind: kind,
                         size: size, fullWidth: fullWidth)
    }
}

private struct StudioButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: StudioButtonKind
    let size: StudioButtonSize
    let fullWidth: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    private var state: ControlState {
        if configuration.isPressed { return .pressed }
        return hovering && isEnabled ? .hover : .rest
    }

    private var isFilled: Bool { kind == .primary || kind == .destructive }

    var body: some View {
        configuration.label
            .font(size.font)
            .lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, kind == .quiet ? 4 : size.horizontalPadding)
            .padding(.vertical, kind == .quiet ? 0 : size.verticalPadding)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(background)
            .overlay(specular)
            .overlay(border)
            .clipShape(shape)
            .shadow(color: glow, radius: 10, y: 3)
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.38)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(reduceMotion ? nil : Motion.press, value: configuration.isPressed)
            .animation(reduceMotion ? nil : Motion.hover, value: hovering)
            .onHover { inside in
                guard !reduceMotion else { return }
                hovering = inside && isEnabled
            }
            .accessibilityAddTraits(.isButton)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: size.radius, style: .continuous)
    }

    private var foreground: Color {
        switch kind {
        case .primary, .destructive: return .white
        case .secondary: return Color.white.opacity(hovering ? 1.0 : 0.88)
        case .quiet: return hovering ? Color.white.opacity(0.95) : Palette.textSecondary
        }
    }

    @ViewBuilder
    private var background: some View {
        switch kind {
        case .primary:
            shape.fill(
                LinearGradient(colors: [Palette.accentBright, Palette.accent, Palette.accentDeep],
                               startPoint: .top, endPoint: .bottom)
            )
            .overlay(shape.fill(Color.white.opacity(state == .hover ? 0.10 : 0)))
            .overlay(shape.fill(Color.black.opacity(state == .pressed ? 0.14 : 0)))
        case .destructive:
            shape.fill(Palette.danger.opacity(state == .pressed ? 0.9 : 0.78))
        case .secondary:
            shape.fill(Palette.surface(state))
        case .quiet:
            shape.fill(Color.white.opacity(state == .rest ? 0 : 0.08))
        }
    }

    /// A thin highlight across the top edge: the light-catching part of the glass.
    private var specular: some View {
        shape
            .fill(
                LinearGradient(
                    colors: isFilled
                        ? [Color.white.opacity(0.16), Color.white.opacity(0)]
                        : [Color.white.opacity(0.09), Color.white.opacity(0)],
                    startPoint: .top, endPoint: .center
                )
            )
            .allowsHitTesting(false)
            .opacity(isEnabled ? 1 : 0.5)
    }

    private var border: some View {
        shape.strokeBorder(
            isFilled
                ? Color.white.opacity(state == .hover ? 0.42 : 0.28)
                : Color.white.opacity(state == .hover ? 0.17 : 0.075),
            lineWidth: 1
        )
    }

    private var glow: Color {
        switch kind {
        case .primary:
            return Palette.accent.opacity(state == .hover ? 0.42 : 0.28)
        case .destructive:
            return Palette.danger.opacity(0.22)
        case .secondary, .quiet:
            return .clear
        }
    }
}

// MARK: - Selectable tiles

/// Card-shaped toggle used by the action grids and the modifier matrix.
struct StudioTileStyle: ButtonStyle {
    var selected = false
    var radius: CGFloat = 9
    var fillsWidth = true

    func makeBody(configuration: Configuration) -> some View {
        StudioTileBody(configuration: configuration, selected: selected,
                       radius: radius, fillsWidth: fillsWidth)
    }
}

private struct StudioTileBody: View {
    let configuration: ButtonStyleConfiguration
    let selected: Bool
    let radius: CGFloat
    let fillsWidth: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    private var state: ControlState {
        if configuration.isPressed { return .pressed }
        return hovering && isEnabled ? .hover : .rest
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }

    var body: some View {
        configuration.label
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .background(
                shape.fill(selected ? Palette.accent.opacity(0.16) : Palette.surface(state))
            )
            .overlay(
                shape.fill(
                    LinearGradient(colors: [Color.white.opacity(selected ? 0.05 : 0.07),
                                            Color.white.opacity(0)],
                                   startPoint: .top, endPoint: .center)
                )
                .allowsHitTesting(false)
            )
            .overlay(
                shape.strokeBorder(
                    selected ? Palette.accent.opacity(0.55)
                             : Color.white.opacity(hovering ? 0.16 : 0.075),
                    lineWidth: 1
                )
            )
            .clipShape(shape)
            .shadow(color: selected ? Palette.accent.opacity(0.20) : .clear, radius: 8, y: 2)
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : Motion.press, value: configuration.isPressed)
            .animation(reduceMotion ? nil : Motion.hover, value: hovering)
            .onHover { inside in
                guard !reduceMotion else { return }
                hovering = inside && isEnabled
            }
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

extension View {
    func studioTile(selected: Bool = false, radius: CGFloat = 9,
                    fillsWidth: Bool = true) -> some View {
        buttonStyle(StudioTileStyle(selected: selected, radius: radius, fillsWidth: fillsWidth))
    }
}

/// Dashed "add another" affordance: still obviously a slot, but it lights up on hover.
struct DashedAddStyle: ButtonStyle {
    var radius: CGFloat = 9

    func makeBody(configuration: Configuration) -> some View {
        DashedAddBody(configuration: configuration, radius: radius)
    }

    private struct DashedAddBody: View {
        let configuration: ButtonStyleConfiguration
        let radius: CGFloat

        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            configuration.label
                .foregroundStyle(hovering && isEnabled
                                 ? Palette.textSecondary : Palette.textTertiary)
                .background(shape.fill(Color.white.opacity(hovering && isEnabled ? 0.055 : 0)))
                .overlay(
                    shape.strokeBorder(
                        hovering && isEnabled ? Palette.accent.opacity(0.55)
                                              : Palette.borderStrong,
                        style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                    )
                )
                .contentShape(shape)
                .opacity(isEnabled ? 1 : 0.35)
                .animation(reduceMotion ? nil : Motion.hover, value: hovering)
                .onHover { inside in
                    guard !reduceMotion else { return }
                    hovering = inside && isEnabled
                }
        }
    }
}

extension View {
    func dashedAddButton(radius: CGFloat = 9) -> some View {
        buttonStyle(DashedAddStyle(radius: radius))
    }
}

/// Borderless icon hit target, for the small destructive affordances inside rows.
struct IconGhostStyle: ButtonStyle {
    var radius: CGFloat = 6

    func makeBody(configuration: Configuration) -> some View {
        IconGhostBody(configuration: configuration, radius: radius)
    }

    private struct IconGhostBody: View {
        let configuration: ButtonStyleConfiguration
        let radius: CGFloat

        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            configuration.label
                .frame(width: 22, height: 22)
                .foregroundStyle(hovering && isEnabled ? Color.white.opacity(0.9)
                                                      : Palette.textTertiary)
                .background(shape.fill(Color.white.opacity(hovering && isEnabled ? 0.10 : 0)))
                .contentShape(shape)
                .opacity(isEnabled ? 1 : 0.3)
                .animation(reduceMotion ? nil : Motion.hover, value: hovering)
                .onHover { inside in
                    guard !reduceMotion else { return }
                    hovering = inside && isEnabled
                }
        }
    }
}

extension View {
    func iconGhostButton(radius: CGFloat = 6) -> some View {
        buttonStyle(IconGhostStyle(radius: radius))
    }
}

// MARK: - Small parts

/// Bold label with an optional right-aligned hint, used to open every inspector section.
struct SectionHeader: View {
    let title: String
    var hint: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 13, weight: .semibold))
            Spacer(minLength: 8)
            if let hint {
                Text(hint).font(.caption).foregroundStyle(Palette.textSecondary)
            }
        }
    }
}

/// Small monospaced-ish pill for a key or modifier, as used in the keystroke rows.
struct Chip: View {
    let text: String
    var highlighted = false
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(highlighted ? Palette.accent.opacity(0.22) : Color.white.opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(highlighted ? Palette.accent.opacity(0.8) : Palette.border)
            )
            .foregroundStyle(highlighted ? Color.white : Color.primary)
    }
}

/// Blue "connected" dot plus text, shown in the window header.
struct StatusPill: View {
    let connected: Bool
    let detail: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(connected ? Color.green : Color.white.opacity(0.25))
                .frame(width: 7, height: 7)
            Text(connected ? "Connected" : "Not connected")
                .font(.callout)
            if !detail.isEmpty {
                Text("·").foregroundStyle(Palette.textTertiary)
                Text(detail).font(.callout).foregroundStyle(Palette.textSecondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Palette.border))
    }
}

/// Key-shaped shortcut hint, sat inside a filled button so the hint never hides the action.
struct KeyCap: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.85))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.white.opacity(0.18))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            )
    }
}

/// Glass pop-up menu, so the last native control in the inspector matches the rest.
struct StudioSelect<Value: Hashable>: View {
    let options: [Value]
    let title: (Value) -> String
    @Binding var selection: Value

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
    }

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button(title(option)) { selection = option }
            }
        } label: {
            HStack(spacing: 8) {
                Text(title(selection))
                    .font(.system(size: 13))
                    .lineLimit(1)
                Spacer(minLength: 6)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.45))
            }
            .foregroundStyle(Color.white.opacity(0.9))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(shape.fill(Palette.surface(hovering && isEnabled ? .hover : .rest)))
            .overlay(
                shape.strokeBorder(Color.white.opacity(hovering && isEnabled ? 0.16 : 0.075),
                                   lineWidth: 1)
            )
            .contentShape(shape)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: false, vertical: true)
        .opacity(isEnabled ? 1 : 0.4)
        .animation(reduceMotion ? nil : Motion.hover, value: hovering)
        .onHover { inside in
            guard !reduceMotion else { return }
            hovering = inside && isEnabled
        }
    }
}

// MARK: - The object

/// A keycap with a lit top face, a front lip and a shadow in the case — plus a press that sinks.
struct KeyCapStyle: ButtonStyle {
    var selected = false
    var unassigned = false

    func makeBody(configuration: Configuration) -> some View {
        KeyCapBody(configuration: configuration,
                   selected: selected,
                   unassigned: unassigned)
    }
}

private struct KeyCapBody: View {
    let configuration: ButtonStyleConfiguration
    let selected: Bool
    let unassigned: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    private var pressed: Bool { configuration.isPressed }
    private var sink: CGFloat { pressed ? 4 : 0 }

    private var capShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
    }

    private var skirtShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 15, style: .continuous)
    }

    var body: some View {
        ZStack(alignment: .top) {
            // Front lip: the part of the cap that faces you, always darker than the face.
            skirtShape
                .fill(Palette.keySkirt)
                .overlay(
                    skirtShape.strokeBorder(Color.black.opacity(0.5), lineWidth: 1)
                )
                // The lip is only visible below the face, so the skirt sits lower.
                .offset(y: 7)
                .shadow(color: .black.opacity(0.55), radius: 6, y: 4)

            configuration.label
                .background(
                    capShape.fill(
                        LinearGradient(
                            colors: hovering
                                ? [Palette.keyFaceTop.hovered, Palette.keyFaceBottom.hovered]
                                : [Palette.keyFaceTop.rest, Palette.keyFaceBottom.rest],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                )
                // Light catching the top edge of the face.
                .overlay(
                    capShape
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.14), Color.white.opacity(0.02)],
                                startPoint: .top, endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
                // Shade where the face rolls away at the bottom.
                .overlay(
                    capShape
                        .strokeBorder(Color.black.opacity(0.55), lineWidth: 1)
                        .padding(1)
                        .blur(radius: 1)
                )
                .overlay(alignment: .top) {
                    // A soft specular patch, off-centre, like a light above the desk.
                    Ellipse()
                        .fill(Color.white.opacity(hovering ? 0.09 : 0.06))
                        .frame(height: 52)
                        .blur(radius: 14)
                        .padding(.horizontal, 18)
                        .padding(.top, 6)
                        .allowsHitTesting(false)
                }
                .clipShape(capShape)
                .overlay(
                    capShape.strokeBorder(
                        selected ? Palette.accent : Color.clear,
                        lineWidth: selected ? 1.5 : 0
                    )
                )
                .overlay {
                    if unassigned, !selected {
                        capShape.strokeBorder(
                            Palette.textTertiary.opacity(0.45),
                            style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                        )
                    }
                }
                .shadow(color: .black.opacity(pressed ? 0.35 : 0.55),
                        radius: pressed ? 2 : 7,
                        y: pressed ? 1 : 4)
                .shadow(color: selected ? Palette.accent.opacity(0.35) : .clear,
                        radius: 12)
                .offset(y: sink)
        }
        .contentShape(skirtShape)
        .animation(reduceMotion ? nil : Motion.press, value: pressed)
        .animation(reduceMotion ? nil : Motion.hover, value: hovering)
        .onHover { inside in
            guard !reduceMotion else { return }
            hovering = inside
        }
    }
}

extension View {
    func keyCap(selected: Bool = false, unassigned: Bool = false) -> some View {
        buttonStyle(KeyCapStyle(selected: selected, unassigned: unassigned))
    }
}

struct Screw: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(colors: [Color(white: 0.34), Color(white: 0.14)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            Circle().strokeBorder(Color.black.opacity(0.55), lineWidth: 0.5)
            Capsule()
                .fill(Color.black.opacity(0.6))
                .frame(width: 4.5, height: 1.1)
                .rotationEffect(.degrees(-35))
        }
        .frame(width: 8, height: 8)
        .shadow(color: .black.opacity(0.5), radius: 1, y: 0.5)
    }
}

/// The knob as an object: bezel, domed cap, rim highlight, turning groove, indicator.
struct KnobCap: View {
    var selected = false
    var size: CGFloat = 136

    var body: some View {
        ZStack {
            // Bezel: the ring the cap turns inside.
            Circle()
                .fill(
                    LinearGradient(colors: [Color(white: 0.30), Color(white: 0.10)],
                                   startPoint: .top, endPoint: .bottom)
                )
            // Cap: lit from the top-left, falling away to the bottom-right.
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(white: 0.46), Color(white: 0.24), Color(white: 0.13)],
                        center: UnitPoint(x: 0.36, y: 0.28),
                        startRadius: 4,
                        endRadius: size * 0.7
                    )
                )
                .padding(size * 0.06)
            // Rim highlight where the cap meets the bezel.
            Circle()
                .strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.30), Color.white.opacity(0.02)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
                .padding(size * 0.06)
            // Concentric turning groove.
            Circle()
                .strokeBorder(Color.black.opacity(0.28), lineWidth: 1)
                .padding(size * 0.15)
            Capsule()
                .fill(Color.white.opacity(0.92))
                .frame(width: 3, height: size * 0.25)
                .offset(y: -size * 0.2)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle().strokeBorder(selected ? Palette.accent : Color.white.opacity(0.10),
                                  lineWidth: selected ? 2 : 1)
        )
        .shadow(color: selected ? Palette.accent.opacity(0.35) : .clear, radius: 14)
        .shadow(color: .black.opacity(0.55), radius: 14, y: 8)
    }
}
