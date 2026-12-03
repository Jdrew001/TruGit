import SwiftUI

struct PullPrimaryButton: ButtonStyle {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    var tint: Color?
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        let accent = tint ?? theme.pull.mint
        configuration.label
            .font(.system(size: zoom(12), weight: .semibold))
            .padding(.horizontal, zoom(12)).padding(.vertical, zoom(7))
            .foregroundStyle(enabled ? theme.pull.canvas : Color.secondary)
            .background {
                RoundedRectangle(cornerRadius: zoom(6))
                    .fill(enabled ? accent.opacity(configuration.isPressed ? 0.7 : 1) : theme.pull.surface)
                    .shadow(color: accent.opacity(enabled && !configuration.isPressed ? theme.neonGlowOpacity : 0), radius: 6)
            }
    }
}

struct PullStatus: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let status: PullRequestStatus

    var body: some View {
        let color: Color = switch status {
        case .open: theme.pull.mint
        case .draft: .secondary
        case .closed: theme.pull.amber
        case .merged: theme.pull.violet
        }
        Text(status.rawValue).font(zoom.font(.caption).weight(.semibold)).foregroundStyle(color)
            .padding(.horizontal, zoom(7)).padding(.vertical, zoom(3)).background(color.opacity(0.13), in: Capsule())
            .fixedSize()
    }
}

extension View {
    func pullCard() -> some View {
        modifier(PullCardStyle())
    }
}

private struct PullCardStyle: ViewModifier {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    func body(content: Content) -> some View {
        content.background(theme.pull.surface, in: RoundedRectangle(cornerRadius: zoom(8)))
            .overlay { RoundedRectangle(cornerRadius: zoom(8)).strokeBorder(theme.pull.stroke).allowsHitTesting(false) }
    }
}
