import SwiftUI

enum AvatarPerson: String, CaseIterable {
    case user = "You"
    case devin = "Devin"
    case copilot = "Copilot"
    case codex = "Codex"
    case actions = "github-actions"

    var defaultIcon: AvatarIcon {
        switch self {
        case .user: .swiftFox
        case .devin: .devinSpark
        case .copilot: .copilotVisor
        case .codex: .codexMecha
        case .actions: .ciBot
        }
    }

    static func agent(for name: String) -> Self? {
        var login = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if login.hasSuffix("[bot]") { login.removeLast(5) }
        switch login {
        case "devin", "devin ai", "devin.ai", "dev-ai-integration", "devin-ai-integration": return .devin
        case "copilot", "github copilot", "copilot-swe-agent": return .copilot
        case "codex", "openai codex", "chatgpt-codex-connector": return .codex
        case "github-actions", "github actions": return .actions
        default: return nil
        }
    }
}

struct AvatarProfile: Equatable {
    static let preference = "avatarAssignments.v2"
    var author = ""
    var login = ""
    var choices: [String: String] = [:]

    var firstName: String {
        author.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? (login.isEmpty ? "You" : login)
    }

    func icon(for person: AvatarPerson) -> AvatarIcon {
        choices[person.rawValue].flatMap(AvatarIcon.init(rawValue:)) ?? person.defaultIcon
    }

    func icon(for name: String) -> AvatarIcon {
        if let agent = AvatarPerson.agent(for: name) { return icon(for: agent) }
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty || value.caseInsensitiveCompare(author) == .orderedSame ||
            value.caseInsensitiveCompare(login) == .orderedSame { return icon(for: .user) }
        return .octoMerge
    }
}

extension EnvironmentValues {
    @Entry var avatarProfile = AvatarProfile()
}

struct AvatarProvider: ViewModifier {
    let root: URL?
    @Environment(GitHubAccount.self) private var github
    @AppStorage(AvatarProfile.preference) private var assignments = Data()
    @State private var author = ""

    func body(content: Content) -> some View {
        let choices = (try? JSONDecoder().decode([String: String].self, from: assignments)) ?? [:]
        content
            .environment(\.avatarProfile, AvatarProfile(author: author, login: github.login, choices: choices))
            .task(id: root) {
                author = ""
                guard let root else { return }
                let identity = await GitAuthor.read(in: root)
                if !Task.isCancelled { author = identity?.name ?? "" }
            }
    }
}

struct AvatarBadge: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let icon: AvatarIcon
    let size: CGFloat

    var body: some View {
        Image(nsImage: icon.image(in: theme))
            .resizable()
            .padding(zoom(1))
            .frame(width: zoom(size), height: zoom(size))
            .background(theme.workspace.selection, in: Circle())
            .overlay { Circle().strokeBorder(theme.workspace.divider, lineWidth: zoom(1)) }
            .accessibilityHidden(true)
    }
}

struct AuthorAvatar: View {
    @Environment(\.avatarProfile) private var profile
    let name: String
    var size: CGFloat = 20

    static func displayName(for login: String) -> String {
        AvatarPerson.agent(for: login)?.rawValue ?? login
    }

    var body: some View {
        AvatarBadge(icon: profile.icon(for: name), size: size)
    }
}

struct ToolbarAvatar: View {
    @Environment(SettingsPresentation.self) private var settings
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.avatarProfile) private var profile

    var body: some View {
        let icon = profile.icon(for: .user)
        Button { settings.open(.appearance) } label: {
            HStack(spacing: zoom(6)) {
                AvatarBadge(icon: icon, size: 22)
                Text(profile.firstName)
                    .font(.system(size: zoom(11.5), weight: .medium))
                    .lineLimit(1).frame(maxWidth: zoom(82), alignment: .leading).fixedSize()
            }
            .padding(.leading, zoom(4)).padding(.trailing, zoom(10)).padding(.vertical, zoom(2))
            .foregroundStyle(theme.workspace.primary)
            .background(theme.workspace.card, in: Capsule())
            .overlay { Capsule().strokeBorder(theme.workspace.divider) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Customize Avatar & Theme")
        .accessibilityValue(icon.name)
        .help("Customize Avatar & Theme (⌘,)")
    }
}
