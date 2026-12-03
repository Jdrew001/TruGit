import SwiftUI

enum AuthorBrand {
    static let devinMark = "DevinMark"

    static func isDevin(_ author: String) -> Bool {
        switch author.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "devin ai", "devin.ai",
             "dev-ai-integration", "dev-ai-integration[bot]",
             "devin-ai-integration", "devin-ai-integration[bot]":
            return true
        default:
            return false
        }
    }
}

struct AuthorAvatar: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(AvatarPreferences.self) private var avatars
    let name: String
    var size: CGFloat = 27
    var identity: AvatarIdentity?
    static func displayName(for login: String) -> String {
        AuthorBrand.isDevin(login) ? "Devin" : login
    }

    private var tint: Color {
        if AuthorBrand.isDevin(name) { return .white }
        let palette = [theme.pull.blue, theme.pull.violet, theme.pull.mint, theme.pull.amber]
        let index = name.utf8.reduce(0) { ($0 + Int($1)) % palette.count }
        return palette[index]
    }

    var body: some View {
        let author = identity ?? .github(name)
        Group {
            if let preset = avatars.appearance.preset(for: author) {
                AvatarArtwork(preset: preset, size: size)
                    .overlay { Circle().strokeBorder(theme.pull.stroke) }
            } else {
                defaultArtwork
            }
        }
        .contextMenu {
            if name != "GitHub" && name != "Unknown author" {
                Button("Assign avatar…") { avatars.editing = avatars.target(for: author) }
            }
        }
        .accessibilityHidden(true)
    }

    private var defaultArtwork: some View {
        Group {
            if AuthorBrand.isDevin(name) {
                Image(AuthorBrand.devinMark).renderingMode(.template).resizable().scaledToFit()
                    .frame(width: zoom(size * 0.58), height: zoom(size * 0.58))
            } else {
                Text(identity?.nameInitials ?? String(name.prefix(2)).uppercased())
                    .font(.system(size: zoom(size * 0.36), weight: .bold, design: .rounded))
            }
        }
            .foregroundStyle(tint).frame(width: zoom(size), height: zoom(size))
            .background(tint.opacity(0.15), in: Circle())
            .overlay { Circle().strokeBorder(tint.opacity(0.25)) }
    }
}
