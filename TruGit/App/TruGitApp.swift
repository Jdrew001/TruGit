import SwiftUI

@main
struct TruGitApp: App {
    @StateObject private var updates = AppUpdates()
    @State private var github = GitHubAccount()
    @State private var avatars = AvatarPreferences()
    @State private var model = RepositoryModel()
    @State private var feedback: FeedbackKind?
    @AppStorage("appZoom") private var zoom = AppZoom.initialValue
    @AppStorage("appTheme") private var theme = AppTheme.trugit

    var body: some Scene {
        Window("TruGit", id: "main") {
            VStack(spacing: 0) {
                AppZoomViewport { RepositoryView(model: model) }
                    .ignoresSafeArea(.container, edges: model.activeTab == nil ? [] : .top)
                AppStatusBar(fetchStatus: model.activeFetchStatus) { feedback = $0 }
            }
            .workspaceSheet(item: $feedback) { kind in
                FeedbackView(kind: kind).appZoomTypography()
            }
            .environmentObject(updates)
            .environment(github)
            .environment(avatars)
            .onChange(of: github.login, initial: true) { _, login in
                avatars.githubAuthor = login.isEmpty ? nil : .github(login)
            }
            .environment(\.appZoom, $zoom)
            .environment(\.appTheme, theme)
            .tint(theme == .trugit ? nil : theme.workspace.accent)
            .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1340, height: 800)
        .commands {
            CommandGroup(after: .appInfo) {
                if updates.configured {
                    Button("Check for Updates…", action: updates.check).disabled(!updates.canCheck)
                }
            }
            CommandGroup(after: .help) {
                ForEach(FeedbackKind.allCases) { kind in
                    Button(kind.title + "…") { feedback = kind }
                }
            }
            CommitCommands()
            AppZoomCommands(zoom: $zoom)
            ReferenceFilterCommands()
            CommandGroup(replacing: .newItem) {
                Button("Add Repository…", action: model.openRepository)
                    .keyboardShortcut("o")
                    .disabled(model.isLoading)
                Button("Clone Repository…", action: model.showCloneSheet)
                    .disabled(model.isLoading)
                Button("Initialize Repository…") { model.chooseFolder(for: .initialize) }
                    .disabled(model.isLoading)
                Button("Close Repository Tab", action: model.closeActiveTab)
                    .keyboardShortcut("w")
                    .disabled(model.activeTab == nil)
                Button("Refresh", action: model.refresh)
                    .keyboardShortcut("r")
                    .disabled(model.activeTab == nil || model.isLoading)
            }
        }
        Settings {
            TruGitSettings(selectedTheme: $theme)
                .appZoomTypography()
                .environment(\.appZoom, $zoom)
                .environment(\.appTheme, theme)
                .environment(github)
                .environment(avatars)
                .environmentObject(updates)
        }
    }
}

private struct ReferenceFilterShortcutKey: FocusedValueKey {
    typealias Value = () -> Void
}

extension FocusedValues {
    var filterReferences: (() -> Void)? {
        get { self[ReferenceFilterShortcutKey.self] }
        set { self[ReferenceFilterShortcutKey.self] = newValue }
    }
}

private struct ReferenceFilterCommands: Commands {
    @FocusedValue(\.filterReferences) private var focus

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button("Filter References") { focus?() }
                .keyboardShortcut("f")
                .disabled(focus == nil)
        }
    }
}

private struct CommitShortcutKey: FocusedValueKey {
    typealias Value = () -> Void
}

extension FocusedValues {
    var commitStagedChanges: (() -> Void)? {
        get { self[CommitShortcutKey.self] }
        set { self[CommitShortcutKey.self] = newValue }
    }
}

private struct CommitCommands: Commands {
    @FocusedValue(\.commitStagedChanges) private var commit

    var body: some Commands {
        CommandGroup(after: .saveItem) {
            Button("Commit Staged Changes") { commit?() }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(commit == nil)
        }
    }
}
