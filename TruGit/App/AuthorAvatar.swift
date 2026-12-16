import SwiftUI

struct AuthorAvatar: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let name: String
    var size: CGFloat = 27
    var account = false

    static func displayName(for login: String) -> String {
        switch login.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "devin ai", "devin.ai",
             "dev-ai-integration", "dev-ai-integration[bot]",
             "devin-ai-integration", "devin-ai-integration[bot]":
            return "Devin"
        default:
            return login
        }
    }

    static func initials(for name: String) -> String {
        let words = displayName(for: name).split(whereSeparator: \.isWhitespace)
        guard let first = words.first else { return "?" }
        if words.count > 1, let last = words.last {
            return (first.prefix(1) + last.prefix(1)).uppercased()
        }
        return first.prefix(2).uppercased()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: zoom(size / (account ? 3 : 2)), style: .circular)
        Text(Self.initials(for: name))
            .font(.system(size: zoom(account ? 13 : size * 8.5 / 16), weight: .semibold))
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, zoom(1))
            .foregroundStyle(theme.workspace.primary)
            .frame(width: zoom(size), height: zoom(size))
            .background(theme.workspace.primary.opacity(account ? 0.08 : 0.12), in: shape)
            .accessibilityHidden(true)
    }
}
