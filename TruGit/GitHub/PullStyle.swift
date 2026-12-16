import SwiftUI

extension AppTheme {
    var pullActionLabel: Color {
        self == .defaultTheme ? .white : workspace.commitButtonLabel
    }
}

/// PR buttons use the same typography as the conversation. Keep the shape
/// specific to its location, including the compact controls in popovers.
struct PullActionStyle: ButtonStyle {
    enum Kind {
        case submitReview, comment, close, primary, secondary, disclosure
    }

    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    private let kind: Kind
    private let working: Bool

    init(_ kind: Kind, working: Bool = false) {
        self.kind = kind
        self.working = working
    }

    private var metrics: (size: CGFloat, inset: CGFloat, height: CGFloat, radius: CGFloat) {
        switch kind {
        case .submitReview: (12, 14, 30, 15)
        case .comment: (12, 16, 30, 12)
        case .close: (11.5, 13, 31, 12)
        case .primary: (11.5, 12, 25.25, 8)
        case .secondary: (11.5, 10, 25.25, 8)
        case .disclosure: (11.5, 13, 27.25, 13.625)
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        let colors = theme.conversation
        let dimensions = metrics
        let shape = RoundedRectangle(cornerRadius: zoom(dimensions.radius), style: .circular)
        let primary = kind == .primary || kind == .submitReview || kind == .comment
        let fill = primary ? colors.accent : kind == .disclosure ? colors.elevated : colors.card
        let foreground = primary ? theme.pullActionLabel : kind == .close ? colors.secondary : colors.primary
        configuration.label
            .font(.conversation(size: zoom(dimensions.size), weight: .medium))
            .lineLimit(1)
            .foregroundStyle(foreground)
            .actionGlimmer(working)
            .padding(.horizontal, zoom(dimensions.inset))
            .frame(minHeight: zoom(dimensions.height))
            .background(fill, in: shape)
            .overlay {
                if kind == .close || kind == .disclosure {
                    shape.strokeBorder(colors.divider, lineWidth: zoom(1)).allowsHitTesting(false)
                }
            }
            .contentShape(shape)
            .modifier(PullButtonFeedback(pressed: configuration.isPressed, working: working))
    }
}

/// Inline controls preserve the exact size of their labels. Toolbar controls
/// add a consistent hit area and a tinted hover background.
struct PullControlStyle: ButtonStyle {
    enum Kind { case toolbar, inline, plain }
    @Environment(\.appZoomLevel) private var zoom
    private let kind: Kind

    init(_ kind: Kind) { self.kind = kind }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: kind == .toolbar ? zoom(22) : nil, minHeight: kind == .toolbar ? zoom(22) : nil)
            .contentShape(Rectangle())
            .modifier(PullButtonFeedback(pressed: configuration.isPressed, kind: kind))
    }
}

private struct PullButtonFeedback: ViewModifier {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false
    let pressed: Bool
    var kind: PullControlStyle.Kind = .plain
    var working = false

    private var opacity: Double {
        if working { return 1 }
        if !enabled { return 0.45 }
        if pressed { return 0.72 }
        return hovered && kind == .plain ? 0.9 : 1
    }

    func body(content: Content) -> some View {
        let active = hovered && enabled
        content
            .underline(active && kind == .inline)
            .background {
                if kind == .toolbar {
                    RoundedRectangle(cornerRadius: zoom(6))
                        .fill(pressed ? theme.workspace.selection : active ? theme.workspace.primary.opacity(0.07) : .clear)
                }
            }
            .opacity(opacity)
            .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: active)
            .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: pressed)
            .onHover { hovered = $0 }
    }
}

struct PullPrimaryButton: ButtonStyle {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var tint: Color?
    var working = false

    func makeBody(configuration: Configuration) -> some View {
        let accent = tint ?? theme.workspace.accent
        let highlighted = enabled || working
        configuration.label
            .actionGlimmer(working)
            .font(.system(size: zoom(11.5), weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, zoom(12)).padding(.vertical, zoom(5))
            .foregroundStyle(highlighted ? accent.contrastingLabel : Color.secondary)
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
            .overlay { shape.strokeBorder(theme.pull.stroke).allowsHitTesting(false) }
    }
}
