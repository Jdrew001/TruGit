import SwiftUI

enum PreferenceKey {
    static let settingsSection = "settingsSection"
    static let launchAnimation = "showLaunchAnimation"
    static let commitAction = "commitButtonAction"
    static let workingTree = "workingChangesTree"
    static let workingDescending = "workingChangesDescending"
    static let historyTree = "commitInspectorTree"
    static let historyDescending = "commitInspectorDescending"
}

enum SettingsSection: String, CaseIterable {
    case workspace = "Workspace"
    case avatars = "Avatars"
    case github = "GitHub"
    case updates = "Updates"

    var icon: String {
        switch self {
        case .workspace: "rectangle.split.3x1"
        case .avatars: "person.crop.circle"
        case .github: "key.horizontal"
        case .updates: "arrow.down.circle"
        }
    }
}

struct TruGitSettings: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Binding var selectedTheme: AppTheme
    @AppStorage(PreferenceKey.settingsSection) private var section = SettingsSection.workspace

    var body: some View {
        let selection = section
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: zoom(4)) {
                ForEach(SettingsSection.allCases, id: \.self) { item in
                    let selected = selection == item
                    Button { section = item } label: {
                        HStack(spacing: zoom(9)) {
                            Image(systemName: item.icon).frame(width: zoom(18))
                            Text(item.rawValue)
                        }
                        .font(.system(size: zoom(13), weight: selected ? .semibold : .regular))
                        .padding(.horizontal, zoom(10)).frame(maxWidth: .infinity, alignment: .leading).frame(height: zoom(32))
                        .foregroundStyle(selected ? theme.pull.mint : .primary)
                        .background(selected ? theme.pull.mint.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: zoom(6)))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                }
                Spacer()
            }
            .padding(zoom(12)).frame(width: zoom(145)).background(theme.pull.rail)
            Divider()
            ScrollView {
                switch selection {
                case .workspace: WorkspaceSettings(theme: $selectedTheme).padding(zoom(22))
                case .avatars: AvatarSettings().padding(zoom(22))
                case .github: GitHubAccountView().padding(zoom(16))
                case .updates: UpdateSettings()
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(width: zoom(648), height: zoom(436))
        .background(theme.pull.canvas)
        .tint(theme.pull.mint)
        .preferredColorScheme(.dark)
    }
}

private struct WorkspaceSettings: View {
    @Environment(\.appZoomLevel) private var zoom
    @Binding var theme: AppTheme
    @AppStorage(PreferenceKey.launchAnimation) private var launchAnimation = true
    @AppStorage(PreferenceKey.commitAction) private var action = CommitButtonAction.commitAndPush
    @AppStorage(PreferenceKey.workingTree) private var workingTree = true
    @AppStorage(PreferenceKey.workingDescending) private var workingDescending = false
    @AppStorage(PreferenceKey.historyTree) private var historyTree = true
    @AppStorage(PreferenceKey.historyDescending) private var historyDescending = false

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(16)) {
            Text("Workspace").font(zoom.font(.title2).bold())
            VStack(alignment: .leading, spacing: zoom(12)) {
                HStack {
                    Text("Color theme")
                    Spacer()
                    Picker("Color theme", selection: $theme) {
                        ForEach(AppTheme.allCases, id: \.self) { theme in
                            Text(theme.title).tag(theme)
                        }
                    }
                    .labelsHidden()
                    .accessibilityLabel("Color theme")
                    .accessibilityIdentifier("color-theme-picker")
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                Divider()
                HStack {
                    Text("Play the launch animation")
                    Spacer()
                    Toggle("Play the launch animation", isOn: $launchAnimation)
                        .labelsHidden().accessibilityLabel("Play the launch animation").toggleStyle(.switch).controlSize(.small)
                }
                Divider()
                HStack {
                    Text("Commit button action")
                    Spacer()
                    Picker("Commit button action", selection: $action) {
                        ForEach(CommitButtonAction.allCases, id: \.self) { action in
                            Text(action.title(amending: false)).tag(action)
                        }
                    }.labelsHidden().accessibilityLabel("Commit button action").pickerStyle(.menu).fixedSize()
                }
            }.padding(zoom(14)).pullCard()

            Text("File lists").font(zoom.font(.headline))
            VStack(spacing: zoom(12)) {
                listOptions("Uncommitted changes", tree: $workingTree, descending: $workingDescending)
                Divider()
                listOptions("Commit history", tree: $historyTree, descending: $historyDescending)
            }.padding(zoom(14)).pullCard()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func listOptions(_ name: String, tree: Binding<Bool>, descending: Binding<Bool>) -> some View {
        HStack(spacing: zoom(8)) {
            Text(name).font(zoom.font(.callout))
            Spacer(minLength: 0)
            HStack(spacing: zoom(8)) {
                Picker("Layout for " + name, selection: tree) {
                    Text("Path").tag(false)
                    Text("Tree").tag(true)
                }
                Picker("Sort order for " + name, selection: descending) {
                    Text("A–Z").tag(false)
                    Text("Z–A").tag(true)
                }
            }.pickerStyle(.segmented).labelsHidden().fixedSize()
        }
    }
}
