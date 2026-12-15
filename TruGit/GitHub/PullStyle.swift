import SwiftUI

struct PullPrimaryButton: ButtonStyle {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var tint: Color?
    var working = false

    func makeBody(configuration: Configuration) -> some View {
        let accent = tint ?? theme.pull.blue
        let highlighted = enabled || working
        configuration.label
            .actionGlimmer(working)
            .font(.system(size: zoom(11.5), weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, zoom(12)).padding(.vertical, zoom(5))
            .foregroundStyle(highlighted ? theme.pull.canvas : Color.secondary)
            .background {
                Capsule().fill(highlighted ? accent.opacity(configuration.isPressed ? 0.76 : 1) : theme.pull.surface)
            }
            .contentShape(Capsule())
            .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: configuration.isPressed)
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
        HStack(spacing: zoom(5)) {
            Circle().fill(color).frame(width: zoom(5), height: zoom(5))
                .accessibilityHidden(true)
            Text(status.rawValue).font(zoom.font(.caption).weight(.medium)).foregroundStyle(color)
        }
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
        let shape = RoundedRectangle(cornerRadius: zoom(10))
        content.background(theme.pull.surface, in: shape)
            .overlay { shape.strokeBorder(theme.pull.stroke.opacity(0.72)).allowsHitTesting(false) }
    }
}
