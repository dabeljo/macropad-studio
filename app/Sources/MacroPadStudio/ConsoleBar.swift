import SwiftUI

/// Bottom console: the 65-byte reports as they go out, collapsed to a single busy line.
struct ConsoleBar: View {
    @EnvironmentObject private var model: StudioModel
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(spacing: 0) {
            if isExpanded {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(model.log) { entry in
                                row(entry).id(entry.id)
                            }
                        }
                        .padding(12)
                    }
                    .frame(height: 132)
                    .onChange(of: model.log.count) { _, _ in
                        if let last = model.log.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }
                Divider().overlay(Palette.border)
            }

            HStack(spacing: 10) {
                Button {
                    isExpanded.toggle()
                } label: {
                    Label("Console",
                          systemImage: isExpanded ? "chevron.down" : "chevron.right")
                        .labelStyle(.titleAndIcon)
                }
                .studioButton(.quiet, size: .small)

                Text(model.log.last?.text ?? "—")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 12)

                Text("HID · 65-byte reports · ID 3 · MI_01")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Palette.textTertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(Palette.panel)
    }

    private func row(_ entry: LogEntry) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon(for: entry.kind))
                .font(.system(size: 10))
                .foregroundStyle(colour(for: entry.kind))
                .padding(.top, 2)
            Text(entry.text)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(entry.kind == .error ? Color.red.opacity(0.9) : Palette.textSecondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func icon(for kind: LogEntry.Kind) -> String {
        switch kind {
        case .info: return "info.circle"
        case .sent: return "arrow.up.right"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    private func colour(for kind: LogEntry.Kind) -> Color {
        switch kind {
        case .info: return Palette.textTertiary
        case .sent: return Palette.accent
        case .error: return .red
        }
    }
}
