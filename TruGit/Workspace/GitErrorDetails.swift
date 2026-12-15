import AppKit
import SwiftUI

struct GitErrorDetails: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let title: String
    let message: String
    var retry: (() -> Void)? = nil
    var retryDisabled = false
    var retrying = false
    var dismiss: (() -> Void)? = nil

    @State private var expanded = false
    @State private var copied = false
    @State private var outputHeight: CGFloat = 24
    private let accent = Color(red: 1, green: 0.57, blue: 0.48)

    private var summary: String {
        let lines = message.split(whereSeparator: \.isNewline)
        for line in lines {
            for prefix in ["fatal: ", "error: "] where line.hasPrefix(prefix) {
                return String(line.dropFirst(prefix.count))
            }
            if line.hasPrefix("CONFLICT") { return String(line) }
        }
        return lines.first.map(String.init) ?? message
    }

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(6)) {
            HStack(alignment: .firstTextBaseline, spacing: zoom(7)) {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(accent)
                    .accessibilityHidden(true)
                Text(title).font(zoom.font(.subheadline).weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: zoom(4))
                if let retry {
                    Button(action: retry) {
                        Label(retrying ? "Retrying…" : "Retry", systemImage: "arrow.clockwise").actionGlimmer(retrying)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(theme.workspace.accent)
                    .disabled(retryDisabled)
                }
                Button {
                    NSPasteboard.general.clearContents()
                    copied = NSPasteboard.general.setString(message, forType: .string)
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                }
                .accessibilityLabel(copied ? "Error copied" : "Copy error")
                .help(copied ? "Copied" : "Copy full error")
                if let dismiss {
                    Button(action: dismiss) { Image(systemName: "xmark") }
                        .accessibilityLabel("Dismiss error").help("Dismiss error")
                }
            }
            .buttonStyle(.borderless)
            .tint(.secondary)
            Text(verbatim: summary)
                .font(zoom.font(.callout))
                .lineLimit(3)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                expanded.toggle()
            } label: {
                HStack(spacing: zoom(4)) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: zoom(9), weight: .semibold))
                    Text(expanded ? "Hide details" : "Show details")
                }
            }
            .buttonStyle(.plain)
            .font(zoom.font(.caption).weight(.medium))
            .foregroundStyle(theme.workspace.accent)
            if expanded {
                WorkspaceScrollView {
                    Text(verbatim: message)
                        .font(zoom.font(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { outputHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(ceil(outputHeight), 144))
                .padding(zoom(8))
                .background(theme.workspace.history, in: RoundedRectangle(cornerRadius: zoom(4)))
            }
        }
        .padding(.horizontal, zoom(12))
        .padding(.vertical, zoom(9))
        .background(theme.workspace.panel, in: RoundedRectangle(cornerRadius: zoom(6)))
        .overlay { RoundedRectangle(cornerRadius: zoom(6)).strokeBorder(theme.workspace.divider) }
        .onChange(of: message) { expanded = false; copied = false }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = false }
        }
    }
}
