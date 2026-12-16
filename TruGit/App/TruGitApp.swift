import SwiftUI

extension EnvironmentValues {
    @Entry var hangMonitor: HangMonitor? = nil
}

@main
struct TruGitApp: App {
    @StateObject private var updates = AppUpdates()
    @State private var github = GitHubAccount()
    @State private var pullMonitor = PullMonitor()
    @State private var crashes = CrashReports()
    @State private var hangs = HangMonitor()
    @State private var model = RepositoryModel()
    @State private var settings = SettingsPresentation()
    @State private var feedback: FeedbackKind?
    @AppStorage("appZoom") private var zoom = AppZoom.initialValue
    @AppStorage(AppTheme.preferenceKey) private var theme = AppTheme.defaultTheme

    init() {
        AppTheme.migratePreference(in: .standard)
    }

    var body: some Scene {
        Window("TruGit", id: "main") {
            VStack(spacing: 0) {
                AppZoomViewport { RepositoryView(model: model) }
                    .ignoresSafeArea(.container, edges: model.activeTab == nil ? [] : .top)
                CrashNotice(reports: crashes)
                AppStatusBar(fetchStatus: model.activeFetchStatus) { feedback = $0 }
            }
            .modifier(SettingsOverlay(settings: settings, theme: $theme, repositoryRoot: model.activeTab?.root) {
                model.success = .init(message: "Saved TruGit settings")
            })
            .environment(settings)
            .onAppear {
                hangs.start { [crashes] in await crashes.scan() }
            }
            .onDisappear { hangs.stop() }
            .onChange(of: model.diagnosticContext, initial: true) { _, context in
                hangs.updateContext(context)
            }
            .task {
                await crashes.scan()
                #if TRUGIT_E2E
                if ProcessInfo.processInfo.environment["TRUGIT_TEST_HANG"] == "1" {
                    try? await Task.sleep(for: .seconds(2))
                    simulateUnresponsiveWindow()
                }
                #endif
            }
            .workspaceSheet(isPresented: $crashes.showingReports) {
                CrashReportsView(reports: crashes).appZoomTypography()
            }
            .workspaceSheet(item: $feedback) { kind in
                FeedbackView(kind: kind).appZoomTypography()
            }
            .modifier(PullMonitoring(model: model))
            .environmentObject(updates)
            .modifier(AvatarProvider(root: model.activeTab?.root))
            .environment(github)
            .environment(pullMonitor)
            .environment(\.hangMonitor, hangs)
            .environment(\.appZoom, $zoom)
            .environment(\.appTheme, theme)
            .background { WindowMenuEvents().accessibilityHidden(true) }
            .background(theme.workspace.window.ignoresSafeArea())
            .tint(theme.workspace.accent)
            .preferredColorScheme(theme.colorScheme)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1340, height: 800)
        .commands {
            SettingsCommands(settings: settings)
            CommandGroup(after: .appInfo) {
                if updates.configured {
                    Button("Check for Updates…", action: updates.check).disabled(!updates.canCheck)
                }
            }
            CommandGroup(after: .help) {
                Button("Crash & Hang Reports…") { crashes.showingReports = true }.disabled(settings.isPresented)
                ForEach(FeedbackKind.allCases) { kind in
                    Button(kind.title + "…") { feedback = kind }.disabled(settings.isPresented)
                }
            }
            CommitCommands(blocked: settings.isPresented)
            AppZoomCommands(zoom: $zoom)
            ReferenceFilterCommands(blocked: settings.isPresented)
            CommandGroup(replacing: .newItem) {
                Button("Add Repository…", action: model.openRepository)
                    .keyboardShortcut("o")
                    .disabled(settings.isPresented || model.isLoading)
                Button("Clone Repository…", action: model.showCloneSheet)
                    .disabled(settings.isPresented || model.isLoading)
                Button("Initialize Repository…") { model.chooseFolder(for: .initialize) }
                    .disabled(settings.isPresented || model.isLoading)
                Button("Close Repository Tab", action: model.closeActiveTab)
                    .keyboardShortcut("w")
                    .disabled(settings.isPresented || model.activeTab == nil)
                Button("Refresh", action: model.refresh)
                    .keyboardShortcut("r")
                    .disabled(settings.isPresented || model.activeTab == nil || model.isLoading)
            }
        }
    }
}

private struct SettingsCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    let settings: SettingsPresentation

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                guard NSApp.keyWindow?.sheetParent == nil, NSApp.keyWindow?.attachedSheet == nil else { return }
                if settings.isPresented {
                    settings.close()
                } else {
                    openWindow(id: "main")
                    settings.open()
                }
            }
            .keyboardShortcut(",")
        }
    }
}

#if TRUGIT_E2E
@MainActor private func simulateUnresponsiveWindow() {
    Thread.sleep(forTimeInterval: 7)
}
#endif

private extension RepositoryModel {
    // Only fixed labels belong here. Paths, ref names and user content stay out of reports.
    var diagnosticContext: String {
        if isLaunching { return "Restoring repositories" }
        guard let tab = activeTab else { return "Repository chooser" }
        let screen: String = switch tab.selection {
        case .changes: "Changes"
        case .pullRequests: "Pull requests"
        case .reference, .history: "Commit history"
        case nil: "Workspace"
        }
        let activity: String = switch tab.activity {
        case .pull: "pull"
        case .push: "push"
        case .actions: "branch action"
        case .commit: "commit"
        case .discard: "discard"
        case .stage: "stage"
        case .unstage: "unstage"
        case .resolve: "resolve conflict"
        case .continueIntegration, .skipIntegration, .abortIntegration: "integration"
        case nil: isLoading ? "loading" : "no active Git operation"
        }
        return screen + " · " + activity
    }
}

private struct PullMonitoring: ViewModifier {
    @Environment(GitHubAccount.self) private var account
    @Environment(PullMonitor.self) private var monitor
    @Environment(\.scenePhase) private var phase
    @Environment(\.openWindow) private var openWindow
    let model: RepositoryModel

    func body(content: Content) -> some View {
        let input = monitor.input(tabs: model.tabs, account: account)
        return content
            .task(id: input) {
                if monitor.showBadge || monitor.notifyAssignments || monitor.notifyReviews,
                   model.tabs.contains(where: { !$0.snapshot.remotes.isEmpty }) {
                    account.restore()
                }
                await monitor.run(input, account: account)
            }
            .onChange(of: phase) {
                if phase == .active { monitor.refresh() }
            }
            .onChange(of: monitor.pendingLink?.id, initial: true) { openNotification() }
    }

    private func openNotification() {
        guard let link = monitor.pendingLink else { return }
        monitor.pendingLink = nil
        let matches = model.tabs.filter { tab in
            monitor.repositories(for: tab.root).contains {
                $0.id.caseInsensitiveCompare(link.repository.id) == .orderedSame
            }
        }
        guard let tab = matches.first(where: { $0.id == model.activeID }) ?? matches.first else { return }
        tab.pendingPull = link
        model.selectTab(tab.id)
        openWindow(id: "main")
        NSApp.activate()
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
    let blocked: Bool
    @FocusedValue(\.filterReferences) private var focus

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button("Filter References") { focus?() }
                .keyboardShortcut("f")
                .disabled(blocked || focus == nil)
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
    let blocked: Bool
    @FocusedValue(\.commitStagedChanges) private var commit

    var body: some Commands {
        CommandGroup(after: .saveItem) {
            Button("Commit Staged Changes") { commit?() }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(blocked || commit == nil)
        }
    }
}
