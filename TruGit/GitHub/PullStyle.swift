import SwiftUI

struct PullPrimaryButton: ButtonStyle {
    @Environment(\.appTheme) private var theme
    var tint: Color?
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        let accent = tint ?? theme.pull.mint
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .foregroundStyle(enabled ? theme.pull.canvas : Color.secondary)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(enabled ? accent.opacity(configuration.isPressed ? 0.7 : 1) : theme.pull.surface)
                    .shadow(color: accent.opacity(enabled && !configuration.isPressed ? theme.neonGlowOpacity : 0), radius: 6)
            }
    }
}

struct PullAvatar: View {
    @Environment(\.appTheme) private var theme
    let name: String
    var size: CGFloat = 27
    private static func isDevin(_ login: String) -> Bool {
        let name = login.lowercased()
        return name == "devin-ai-integration[bot]" || name == "devin-ai-integration"
    }

    static func displayName(for login: String) -> String {
        isDevin(login) ? "Devin" : login
    }

    private var tint: Color {
        if Self.isDevin(name) { return .white }
        let palette = [theme.pull.blue, theme.pull.violet, theme.pull.mint, theme.pull.amber]
        let index = name.utf8.reduce(0) { ($0 + Int($1)) % palette.count }
        return palette[index]
    }

    var body: some View {
        Group {
            if Self.isDevin(name) {
                Image("DevinMark").renderingMode(.template).resizable().scaledToFit()
                    .frame(width: size * 0.58, height: size * 0.58)
            } else {
                Text(String(name.prefix(2)).uppercased())
                    .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
            }
        }
            .foregroundStyle(tint).frame(width: size, height: size)
            .background(tint.opacity(0.15), in: Circle())
            .overlay { Circle().strokeBorder(tint.opacity(0.25)) }.accessibilityHidden(true)
    }
}

struct PullStatus: View {
    @Environment(\.appTheme) private var theme
    let status: PullRequestStatus

    var body: some View {
        let color: Color = switch status {
        case .open: theme.pull.mint
        case .draft: .secondary
        case .closed: theme.pull.amber
        case .merged: theme.pull.violet
        }
        Text(status.rawValue).font(.caption.weight(.semibold)).foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 3).background(color.opacity(0.13), in: Capsule())
            .fixedSize()
    }
}

extension View {
    func pullCard() -> some View {
        modifier(PullCardStyle())
    }
}

private struct PullCardStyle: ViewModifier {
    @Environment(\.appTheme) private var theme
    func body(content: Content) -> some View {
        content.background(theme.pull.surface, in: RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(theme.pull.stroke).allowsHitTesting(false) }
    }
}
