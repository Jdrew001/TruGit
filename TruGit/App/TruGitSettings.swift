import SwiftUI

enum PreferenceKey {
    static let settingsSection = "settingsSection"
    static let launchAnimation = "showLaunchAnimation"
    static let commitAction = "commitButtonAction"
    static let workingTree = "workingChangesTree"
    static let workingDescending = "workingChangesDescending"
    static let historyTree = "commitInspectorTree"
    static let historyDescending = "commitInspectorDescending"
    static let diffLayout = "diffLayout"
    static let diffWrapLines = "diffWrapLines"
}

enum SettingsSection: String, CaseIterable {
    case workspace = "Workspace"
    case appearance = "Appearance"
    case avatars = "Avatars"
    case github = "GitHub"
    case updates = "Updates"
    case shortcuts = "Shortcuts"

    var icon: String {
        switch self {
        case .workspace: "rectangle.split.3x1"
        case .appearance: "circle.lefthalf.filled"
        case .avatars: "person.crop.circle"
        case .github: "key.horizontal"
        case .updates: "arrow.down.circle"
        case .shortcuts: "keyboard"
        }
    }
}

struct TruGitSettings: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selectedTheme: AppTheme
    @AppStorage(PreferenceKey.settingsSection) private var section = SettingsSection.workspace

    var body: some View {
        let selection = section
        VStack(spacing: 0) {
            HStack(spacing: zoom(6)) {
                ForEach(SettingsSection.allCases, id: \.self) { item in
                    let selected = selection == item
                    Button { section = item } label: {
                        VStack(spacing: zoom(4)) {
                            Image(systemName: item.icon)
                                .font(.system(size: zoom(16), weight: .medium))
                                .foregroundStyle(selected ? theme.workspace.accent : .secondary)
                            Text(item.rawValue)
                                .font(.system(size: zoom(11), weight: .medium))
                        }
                        .frame(width: zoom(86), height: zoom(45))
                        .foregroundStyle(selected ? .primary : .secondary)
                        .background(selected ? theme.workspace.segmentActive : Color.clear, in: RoundedRectangle(cornerRadius: zoom(9)))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.vertical, zoom(9)).frame(maxWidth: .infinity).background(theme.pull.rail)
            .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: selection)
            theme.workspace.divider.frame(height: 1)
            ScrollView {
                switch selection {
                case .workspace: WorkspaceSettings().padding(zoom(22))
                case .appearance: AppearanceSettings(theme: $selectedTheme).padding(zoom(22))
                case .avatars: AvatarSettings().padding(zoom(22))
                case .github:
                    VStack(spacing: zoom(16)) {
                        GitHubAccountView()
                        PullRequestSettings()
                    }
                    .padding(zoom(16))
                case .updates: UpdateSettings()
                case .shortcuts: ShortcutSettings().padding(zoom(22))
                }
            }
            .frame(maxWidth: .infinity)
        }
        .font(.system(size: zoom(12.5)))
        .frame(width: zoom(680), height: zoom(500))
        .background(theme.pull.canvas)
        .tint(theme.workspace.accent)
        .preferredColorScheme(theme.colorScheme)
    }
}

private struct PullRequestSettings: View {
    @Environment(PullMonitor.self) private var monitor
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme

    var body: some View {
        @Bindable var monitor = monitor
        VStack(alignment: .leading, spacing: zoom(10)) {
            Text("Pull requests").font(zoom.font(.headline))
            Toggle("Show open count on the Pull Requests button", isOn: $monitor.showBadge)
            Divider()
            Toggle("Notify me when a pull request is assigned to me", isOn: $monitor.notifyAssignments)
            Toggle("Notify me when someone requests my review", isOn: $monitor.notifyReviews)
            Text("TruGit checks open repositories every two minutes while running. Only direct assignments and review requests trigger notifications.")
                .font(zoom.font(.caption)).foregroundStyle(.secondary)
            if monitor.permissionDenied && (monitor.notifyAssignments || monitor.notifyReviews) {
                Text("To receive alerts, allow TruGit in System Settings → Notifications.")
                    .font(zoom.font(.caption)).foregroundStyle(theme.pull.amber)
            }
            if let error = monitor.error {
                Text(error).font(zoom.font(.caption)).foregroundStyle(theme.pull.amber)
            }
        }
        .toggleStyle(.checkbox)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(zoom(22)).frame(width: zoom(440))
        .background(theme.pull.rail, in: RoundedRectangle(cornerRadius: zoom(10)))
    }
}

private struct WorkspaceSettings: View {
    @Environment(\.appZoomLevel) private var zoom
    @AppStorage(PreferenceKey.commitAction) private var action = CommitButtonAction.commitAndPush
    @AppStorage(PreferenceKey.workingTree) private var workingTree = true
    @AppStorage(PreferenceKey.workingDescending) private var workingDescending = false
    @AppStorage(PreferenceKey.historyTree) private var historyTree = false
    @AppStorage(PreferenceKey.historyDescending) private var historyDescending = false
    @AppStorage(PreferenceKey.diffLayout) private var diffLayout: DiffLayout = .split
    @AppStorage(PreferenceKey.diffWrapLines) private var wrapsLines = true

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(16)) {
            Text("Workspace").font(zoom.font(.title2).bold())
            VStack(alignment: .leading, spacing: zoom(12)) {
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

            Text("Local Diffs").font(.system(size: zoom(13), weight: .semibold))
            VStack(spacing: zoom(12)) {
                HStack {
                    Text("Default layout")
                    Spacer()
                    Picker("Default diff layout", selection: $diffLayout) {
                        Text("Split").tag(DiffLayout.split)
                        Text("Unified").tag(DiffLayout.unified)
                    }.labelsHidden().pickerStyle(.segmented).fixedSize()
                }
                Divider()
                Toggle("Wrap long lines", isOn: $wrapsLines).toggleStyle(.switch).controlSize(.small)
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

private struct AppearanceSettings: View {
    @Environment(\.appZoomLevel) private var zoom
    @Binding var theme: AppTheme
    @AppStorage(PreferenceKey.launchAnimation) private var launchAnimation = true

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(16)) {
            Text("Appearance").font(zoom.font(.title2).bold())
            VStack(spacing: zoom(12)) {
                HStack {
                    Text("Color theme")
                    Spacer()
                    Picker("Color theme", selection: $theme) {
                        ForEach(AppTheme.allCases, id: \.self) { theme in Text(theme.title).tag(theme) }
                    }
                    .labelsHidden().pickerStyle(.menu).fixedSize()
                    .accessibilityLabel("Color theme")
                    .accessibilityIdentifier("color-theme-picker")
                }
                Divider()
                Toggle("Play the launch animation", isOn: $launchAnimation).toggleStyle(.switch).controlSize(.small)
            }.padding(zoom(14)).pullCard()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ShortcutSettings: View {
    @Environment(\.appZoomLevel) private var zoom
    private let shortcuts = [
        ("Command Palette", "⌘K"), ("Switch Repository", "⌥⌘P"), ("Toggle Sidebar", "⌘\\"),
        ("Filter References", "⌘F"), ("Changes", "⌘1"), ("Commits", "⌘2"), ("Pull Requests", "⌘3"),
        ("Add Repository", "⌘O"), ("Refresh Repository", "⌘R"), ("Commit Staged Changes", "⌘↩")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(16)) {
            Text("Keyboard Shortcuts").font(zoom.font(.title2).bold())
            VStack(spacing: zoom(8)) {
                ForEach(shortcuts, id: \.0) { name, keys in
                    HStack {
                        Text(name)
                        Spacer()
                        Text(keys).monospaced().foregroundStyle(.secondary)
                    }
                }
            }.padding(zoom(14)).pullCard()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
