import AppKit
import SwiftUI

struct RepositoryWorkspace: View {
    @Environment(PullMonitor.self) private var pullMonitor
    @Environment(SettingsPresentation.self) private var settings
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Bindable var tab: RepositoryTab
    let model: RepositoryModel
    @Binding var sidebarExpanded: Bool
    let performBranchAction: (GitBranchAction) -> Void
    private static let defaultSidebarWidth: Double = 228
    @AppStorage("repositorySidebarWidth") private var sidebarWidth = RepositoryWorkspace.defaultSidebarWidth
    @AppStorage("changesInspectorWidth") private var changesInspectorWidth: Double = 330
    @AppStorage("sidebarBranchOrder") private var branchOrder: SidebarBranchOrder = .ascending
    @AppStorage("pinnedBranchesByRepository") private var savedBranchPins = Data()
    @State private var hoveredBranchID: String?
    @State private var draggingSidebar: CGFloat?
    @State private var draggingChangesInspector: CGFloat?
    @State private var searching = false
    @State private var showingCommands = false
    @State private var linkedPull: PullRequestLink?
    @State private var selectedPullRepo: GitHubRepository?
    @State private var activeDropdown: WorkspaceDropdown?
    @State private var groupEditor: GroupEditor?
    @State private var editingAlias: RepositoryTab?
    @State private var resolvingConflicts = false
    @State private var conflictInitialPath: String?
    @State private var referenceFocusRequest: UUID?
    @Namespace private var workspaceSelection
    @FocusState private var filteringReferences: Bool
    @State private var publishBranch: RepositoryReference?
    @State private var collapsedSearchGroups: Set<String> = []
    @State private var tagTarget: RevisionPoint?
    @State private var branchDraft: BranchDraft?
    @State private var newBranchName = ""
    @State private var revisionReview: RevisionReview?
    @State private var mergeReview: BranchMergeReview?
    @State private var commitBatch: CommitBatch?
    @State private var deleting: BranchDeletion?
    @State private var stashToDelete: GitStash?
    @State private var stashRevealRequest: GitStash?
    @State private var stashRevealError: String?
    @State private var tagToDelete: RepositoryReference?
    @State private var remoteTagReview: RemoteTagReview?

    private var snapshot: RepositorySnapshot { tab.snapshot }
    private var canChangeBranch: Bool { !model.isLoading }
    private var repositoryPinKey: String { snapshot.commonDirectory.path }

    private var branchPinsByRepository: [String: [String]] {
        (try? PropertyListDecoder().decode([String: [String]].self, from: savedBranchPins)) ?? [:]
    }

    private var pinnedBranches: [RepositoryReference] {
        guard let ids = branchPinsByRepository[repositoryPinKey] else { return [] }
        let branches = Dictionary(uniqueKeysWithValues: snapshot.references.filter { $0.kind != .tag }.map { ($0.id, $0) })
        return ids.compactMap { branches[$0] }
    }

    private func toggleBranchPin(_ branch: RepositoryReference) {
        guard branch.kind != .tag, snapshot.references.contains(where: { $0.id == branch.id }) else { return }
        var repositories = branchPinsByRepository
        var pins = repositories[repositoryPinKey] ?? []
        if let index = pins.firstIndex(of: branch.id) { pins.remove(at: index) }
        else { pins.append(branch.id) }
        repositories[repositoryPinKey] = pins.isEmpty ? nil : pins
        if let data = try? PropertyListEncoder().encode(repositories) { savedBranchPins = data }
        hoveredBranchID = nil
    }

    var body: some View {
        VStack(spacing: 0) {
            commandBar
            if resolvingConflicts, let integration = snapshot.repository.integration {
                conflictWorkspace(integration)
            } else if tab.selection == .pullRequests {
                pullRequests
            } else {
                if let destination = tab.pushingTo {
                    HStack(spacing: zoom(7)) {
                        Text("Pushing to " + destination + "…").actionGlimmer()
                        Spacer()
                    }
                    .font(zoom.font(.callout)).padding(.horizontal, zoom(12)).padding(.vertical, zoom(5))
                    .background(theme.workspace.panel)
                }
                if let integration = snapshot.repository.integration {
                    IntegrationBar(integration: integration, operation: snapshot.operationTitle, hasConflicts: hasConflicts,
                                   isBusy: !canChangeBranch, perform: performBranchAction)
                }
                GeometryReader { geo in
                    let limits = CGFloat(150)...max(150, geo.size.width / zoom.scale - 490)
                    let width = min(limits.upperBound, max(limits.lowerBound, draggingSidebar ?? sidebarWidth))
                    HStack(spacing: 0) {
                        if sidebarExpanded {
                            HStack(spacing: 0) {
                                sidebar(compactNavigation: width < 205).frame(width: zoom(width))
                                WidthDivider(label: "Sidebar width", width: width, limits: limits) { value, finished in
                                    if finished { sidebarWidth = value; draggingSidebar = nil }
                                    else { draggingSidebar = value }
                                }.frame(width: zoom(8))
                            }
                            .transition(reduceMotion ? .identity : .move(edge: .leading).combined(with: .opacity))
                        }
                        detail.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .font(.system(size: zoom(12.5)))
        .environment(\.repositoryActivity, tab.activity)
        .accessibilityHidden(activeDropdown != nil || showingCommands)
        .overlayPreferenceValue(WorkspaceDropdownAnchors.self) { anchors in
            WorkspaceDropdownHost(active: activeDropdown, anchors: anchors, dismiss: closeDropdown) { dropdown in
                switch dropdown {
                case .actions: actionsDropdown
                case .repositories: repositoryDropdown
                case .notifications: PullNotificationMenu(dismiss: closeDropdown)
                }
            }
        }
        .overlay { if showingCommands { commandPalette } }
        .onChange(of: settings.isPresented) { _, presented in
            if presented {
                activeDropdown = nil
                showingCommands = false
                filteringReferences = false
            }
        }
        .onExitCommand {
            if showingCommands { setCommandPalette(false) }
            else if activeDropdown != nil { closeDropdown() }
        }
        .tint(theme.workspace.accent)
        .focusedSceneValue(\.filterReferences, focusReferenceFilter)
        .workspaceSheet(item: $groupEditor) { editor in
            GroupNameEditor(editor: editor) { model.organizeTabs(editor.change($0)) }
                .appZoomTypography()
        }
        .workspaceSheet(item: $editingAlias) { repository in
            TabAliasEditor(tab: repository) { model.setAlias($0, for: repository) }
        }
        .navigationTitle(tab.title)
        .navigationSubtitle(snapshot.repository.branch)
        .onChange(of: snapshot.references, initial: true) {
            if case .reference = tab.selection, selectedReference == nil {
                tab.selection = .history
            }
        }
        .onChange(of: tab.referenceFilter) { collapsedSearchGroups.removeAll() }
        .onChange(of: tab.pendingPull?.id, initial: true) {
            guard let link = tab.pendingPull else { return }
            tab.pendingPull = nil
            closeDropdown()
            showingCommands = false
            linkedPull = link
            selectedPullRepo = link.repository
            navigate(to: .pullRequests)
        }
        .onChange(of: snapshot.repository.integration) {
            if snapshot.repository.integration == nil {
                resolvingConflicts = false
                conflictInitialPath = nil
            }
        }
        .onChange(of: tab.historySelection) {
            tab.diff = nil
            if let stashRevealRequest, tab.historySelection?.stashID != stashRevealRequest.id {
                self.stashRevealRequest = nil
            }
            if tab.historySelection?.stashID == nil, tab.commitJump?.preservesSelection == true {
                tab.commitJump = nil
            }
        }
        .task(id: stashRevealRequest) {
            if let stashRevealRequest { await resolveStashReveal(stashRevealRequest) }
        }
        .onChange(of: tab.selection) {
            if tab.selection != .pullRequests { linkedPull = nil }
            tab.diff = nil
            if let reference = selectedReference {
                tab.commitJump = CommitJump(commitID: reference.commitID)
            }
        }
        .workspaceSheet(isPresented: namingBranch) {
            if let draft = branchDraft {
                WorkspaceNameDialog(title: draft.title, message: branchNameMessage(draft), field: "Branch name",
                                    name: $newBranchName, submitTitle: "Create and Switch",
                                    canSubmit: !trimmedBranchName.isEmpty && !branchNameTaken && canMoveBranches) {
                    performBranchAction(draft.action(named: trimmedBranchName))
                }
            }
        }
        .workspaceConfirmation(item: $stashToDelete) { stash in
            WorkspaceDecision(title: "Delete Stash?",
                              message: "Remove \(stash.selector) “\(stash.displayName)” from this repository’s stash list?",
                              icon: "tray", actions: [.init(title: "Delete Stash", destructive: true) {
                                  performBranchAction(.stashEntry(.delete, stash))
                              }])
        }
        .workspaceConfirmation(item: $stashRevealError) { message in
            WorkspaceDecision(title: "Couldn’t Reveal Base Commit", message: message, cancelTitle: "OK")
        }
        .workspaceConfirmation(item: $tagToDelete) { tag in
            WorkspaceDecision(title: "Delete Local Tag?", message: "Delete “\(tag.name)” from this local repository?",
                              icon: "tag", actions: [.init(title: "Delete Local Tag", destructive: true, enabled: canMoveBranches) {
                                  if canMoveBranches { performBranchAction(.deleteLocalTag(tag)) }
                              }])
        }
        .workspaceSheet(item: $publishBranch) { branch in
            PublishBranchSheet(branch: branch, remotes: snapshot.remotes) { remote, url in
                performBranchAction(.publish(branch, remote: remote, newURL: url))
            }
            .appZoomTypography()
        }
        .workspaceSheet(item: $tagTarget) { point in
            CreateTagSheet(point: point, tags: Set(snapshot.references.filter { $0.kind == .tag }.map(\.name)),
                           remotes: snapshot.remotes) { performBranchAction(.revision($0)) }
                .appZoomTypography()
        }
        .workspaceSheet(item: $remoteTagReview) { review in
            DeleteRemoteTagSheet(review: review, canDelete: canMoveBranches && tab.root == review.root) { deletion in
                guard canMoveBranches, tab.root == review.root else { return }
                performBranchAction(.deleteRemoteTag(deletion))
            }
            .appZoomTypography()
        }
        .workspaceSheet(item: $deleting) { choice in
            BranchDeletePrompt(choice: choice) { deletion, force in
                performBranchAction(.deleteBranch(deletion, forceLocal: force))
            }
            .appZoomTypography()
        }
        .workspaceSheet(item: $commitBatch) { batch in
            CommitBatchSheet(batch: batch, otherWorktree: snapshot.otherWorktree, addFromGraph: pickMoreCommits) { performBranchAction(.revision($0)) }
                .appZoomTypography()
        }
        .workspaceSheet(item: $mergeReview) { review in
            MergeBranchesSheet(review: review, root: tab.root, current: snapshot.repository.branch, otherWorktree: snapshot.otherWorktree,
                               canMerge: canMoveBranches) { performBranchAction(.revision($0)) }
                .appZoomTypography()
        }
        .workspaceSheet(item: $revisionReview) { review in
            RevisionActionsSheet(review: review, root: tab.root, current: snapshot.repository.branch, otherWorktree: snapshot.otherWorktree, addFromGraph: pickMoreCommits) {
                performBranchAction(.revision($0))
            }
            .appZoomTypography()
        }
    }

    private var current: RepositoryReference? {
        snapshot.checkedOutBranch
    }

    private var commandBar: some View {
        HStack(spacing: zoom(8)) {
            if tab.selection != .pullRequests && !resolvingConflicts {
                barButton(sidebarExpanded ? "Hide Sidebar" : "Show Sidebar", "sidebar.leading", "Toggle Sidebar (⌘\\)") {
                    setSidebarExpanded(!sidebarExpanded)
                }
                .foregroundStyle(.secondary)
                .keyboardShortcut("\\")
                theme.workspace.divider.frame(width: 1, height: zoom(16))
                    .padding(.leading, zoom(3)).padding(.trailing, zoom(2))
                    .accessibilityHidden(true)
            }
            repositoryBreadcrumb
            if snapshot.repository.integration != nil { conflictButton }
            if #available(macOS 15, *) {
                Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture())
            } else {
                Spacer(minLength: zoom(4))
            }
            if !resolvingConflicts && (!sidebarExpanded || tab.selection == .pullRequests) {
                workspaceNavigation(compact: true)
            }
            syncControls
            actionsMenu
            commandPaletteButton
            ToolbarAvatar()
            PullNotificationBell(showing: activeDropdown == .notifications) { showDropdown(.notifications) }
            Button { settings.open() } label: {
                WorkspaceToolbarIcon(name: "gearshape")
            }
                .buttonStyle(WorkspaceToolbarButtonStyle())
                .accessibilityLabel("Settings").help("Settings (⌘,)")
        }
        .padding(.leading, 82).padding(.trailing, zoom(10)).frame(height: zoom(48))
        .background {
            chromeBackground(theme.workspace.titlebar)
        }
        .overlay(alignment: .bottom) { theme.workspace.divider.frame(height: 1).allowsHitTesting(false) }
    }

    private func branchNameMessage(_ draft: BranchDraft) -> String {
        branchNameTaken ? draft.message + " A local branch already uses that name. Enter a different name." : draft.message
    }

    private var repositoryBreadcrumb: some View {
        let group = model.tabGroups.first { $0.members.contains(tab.id.path) }
        return WorkspaceBreadcrumb(repository: tab.title, branch: snapshot.repository.branch, group: group?.name,
                                   expanded: activeDropdown == .repositories) { showDropdown(.repositories) }
            .appContextMenu {
                AppMenuItem.submenu("Switch Branch", systemImage: "arrow.triangle.branch") { branchMenuItems }
                if let current { current.copyNameItem }
                AppMenuItem("Clone Repository…", systemImage: "arrow.down.doc", isEnabled: !model.isLoading,
                            action: model.showCloneSheet)
                repositoryTabMenu(tab: tab, model: model, editGroup: editGroup, editAlias: editAlias, includesClose: true)
            }
            .accessibilityAction(named: "Edit Tab Alias") { editAlias(tab) }
    }

    private var repositoryDropdown: some View {
        RepositorySwitcher(model: model, select: { repository in
            closeDropdown()
            model.selectTab(repository.id)
        }, add: { groupID in
            closeDropdown()
            if let groupID { model.openRepository(in: groupID) }
            else { model.openRepository() }
        }, editGroup: editGroup, editAlias: editAlias)
    }

    private func editGroup(_ editor: GroupEditor) {
        closeDropdown()
        groupEditor = editor
    }

    private func editAlias(_ repository: RepositoryTab) {
        closeDropdown()
        editingAlias = repository
    }

    private func showDropdown(_ dropdown: WorkspaceDropdown) {
        searching = false
        filteringReferences = false
        withAnimation(WorkspaceMotion.selection(reduceMotion: reduceMotion)) {
            activeDropdown = activeDropdown == dropdown ? nil : dropdown
        }
    }

    private func closeDropdown() {
        withAnimation(WorkspaceMotion.selection(reduceMotion: reduceMotion)) { activeDropdown = nil }
    }

    private func toggleCommandPalette() {
        closeDropdown()
        searching = false
        setCommandPalette(!showingCommands)
    }

    private func setCommandPalette(_ presented: Bool) {
        if presented { filteringReferences = false }
        withAnimation(WorkspaceMotion.panel(reduceMotion: reduceMotion)) { showingCommands = presented }
    }

    private var pullRequests: some View {
        PullRequestsView(root: tab.root, remotes: snapshot.remotes, branch: snapshot.repository.branch,
                         didMerge: { model.success = .init(message: $0) }, linkedPull: $linkedPull,
                         selectedRepo: $selectedPullRepo,
                         back: { navigate(to: .history) })
    }

    private var commandPalette: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.55).onTapGesture { setCommandPalette(false) }.accessibilityHidden(true)
            WorkspaceCommandPalette(root: tab.root, commands: workspaceCommands, repositoryCommands: repositoryCommands,
                                    references: snapshot.references, openCommit: { showCommit($0.id) },
                                    openReference: selectReference, openPull: { link in
                                        linkedPull = link
                                        navigate(to: .pullRequests)
                                    }, dismiss: { setCommandPalette(false) })
            .padding(.top, zoom(90))
        }
        .transition(reduceMotion ? .identity : .opacity)
    }

    private var conflictButton: some View {
        let count = snapshot.repository.changes.count { $0.staged == .conflict }
        let tint = theme.pull.amber
        return Button { openConflicts() } label: {
            HStack(spacing: zoom(6)) {
                Image(systemName: "exclamationmark.triangle").accessibilityHidden(true)
                Text(count > 0 ? "Conflicts" : "Resolve Conflicts").lineLimit(1)
                if count > 0 {
                    Text(count, format: .number)
                        .font(.system(size: zoom(10), weight: .medium, design: .monospaced))
                        .padding(.horizontal, zoom(6)).frame(height: zoom(16))
                        .background(theme.patch.warning, in: Capsule())
                }
            }
            .font(.system(size: zoom(12), weight: .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, zoom(10)).frame(height: zoom(27))
            .background(theme.workspace.history.opacity(0.45), in: Capsule())
            .overlay { Capsule().strokeBorder(tint.opacity(0.28)).allowsHitTesting(false) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).keyboardShortcut("m", modifiers: [.command, .option])
        .accessibilityLabel(count > 0 ? "Conflicts \(count)" : "Resolve Conflicts")
        .help("Resolve Merge Conflicts (⌥⌘M)")
    }

    private func openConflicts(path: String? = nil) {
        guard snapshot.repository.integration != nil else { return }
        conflictInitialPath = path
        withAnimation(WorkspaceMotion.panel(reduceMotion: reduceMotion)) { resolvingConflicts = true }
    }

    private func conflictWorkspace(_ integration: GitIntegration) -> some View {
        ConflictResolutionWorkspace(root: tab.root, integration: integration, operation: snapshot.operationTitle,
                                    branch: snapshot.repository.branch, snapshotID: snapshot.worktreeRevision,
                                    changes: snapshot.repository.changes, busy: !canChangeBranch, initialPath: conflictInitialPath,
                                    leave: { withAnimation(WorkspaceMotion.panel(reduceMotion: reduceMotion)) { resolvingConflicts = false } },
                                    save: { performBranchAction(.resolve($0, $1)) },
                                    continueIntegration: { performBranchAction(.continueIntegration(integration)) },
                                    skipIntegration: { performBranchAction(.skipIntegration(integration)) },
                                    abortIntegration: { performBranchAction(.abortIntegration(integration)) })
    }

    private func chromeBackground(_ color: Color) -> some View {
        ZStack {
            if reduceTransparency { theme.workspace.window } else { Rectangle().fill(.bar) }
            color
        }
    }

    @AppMenuBuilder
    private var branchMenuItems: [AppMenuItem] {
        if let current {
            AppMenuItem("Show Checked-Out Branch in Graph", systemImage: "scope") {
                closeDropdown()
                selectReference(current)
            }
            AppMenuItem.divider
        }
        for ref in snapshot.references where ref.kind == .local {
            AppMenuItem(ref.name, isEnabled: canMoveBranches, isSelected: snapshot.isCheckedOut(ref)) {
                closeDropdown()
                checkout(ref)
            }
        }
    }

    private var syncControls: some View {
        let pulling = tab.activity == .pull
        let pushing = tab.activity == .push
        return HStack(spacing: 0) {
            Button(action: pullCurrentBranch) {
                syncLabel("Pull", icon: "arrow.down", working: pulling)
            }
            .buttonStyle(WorkspaceToolbarButtonStyle(working: pulling))
            .accessibilityValue(pulling ? "Pulling…" : "")
            .help("Fast-forward from the upstream branch (⇧⌘L)")
            .keyboardShortcut("l", modifiers: [.command, .shift])
            .disabled(!canPullCurrentBranch)
            Button(action: pushSelectedBranch) {
                syncLabel("Push", icon: "arrow.up", working: pushing)
            }
            .buttonStyle(WorkspaceToolbarButtonStyle(working: pushing))
            .accessibilityValue(pushing ? "Pushing…" : "")
            .help(pushHelp(for: toolbarPushBranch))
            .keyboardShortcut("p")
            .disabled(!canPushSelectedBranch)
        }
        .padding(zoom(2))
        .background { ToolbarOutline() }
        .fixedSize()
    }

    private func syncLabel(_ title: String, icon: String, working: Bool) -> some View {
        HStack(spacing: zoom(7)) {
            Image(systemName: working ? "hourglass" : icon)
                .frame(width: zoom(13))
                .foregroundStyle(working ? theme.workspace.accent : Color.secondary)
                .accessibilityHidden(true)
            Text(title).actionGlimmer(working)
        }
        .font(.system(size: zoom(13), weight: .regular))
        .padding(.horizontal, zoom(11)).frame(height: zoom(27))
        .contentShape(Rectangle())
    }

    private var actionsMenu: some View {
        WorkspaceActionsButton(title: "Actions", showing: activeDropdown == .actions, working: tab.activity == .actions) {
            showDropdown(.actions)
        }
        .help("Repository actions")
    }

    private var commandPaletteButton: some View {
        Button(action: toggleCommandPalette) {
            HStack(spacing: zoom(5)) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: zoom(13), weight: .regular))
                Text("⌘K").font(.system(size: zoom(12), design: .monospaced))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, zoom(11)).frame(height: zoom(30))
            .background { ToolbarOutline(selected: showingCommands) }
            .contentShape(Rectangle())
        }
        .buttonStyle(WorkspaceToolbarButtonStyle())
        .fixedSize()
        .keyboardShortcut("k")
        .accessibilityLabel("Command Palette")
        .help("Search commands, repositories, branches, and commits (⌘K)")
        .popover(isPresented: $searching, arrowEdge: .bottom) {
            CommitSearch(root: tab.root) { commit in
                showCommit(commit.id)
                searching = false
            }.appZoomTypography()
        }
    }

    private var actionsDropdown: some View {
        var sensitive: [WorkspaceCommand] = []
        if let branch = toolbarPushBranch, snapshot.forcePushTarget(for: branch) != nil {
            sensitive.append(WorkspaceCommand("Force Push with Lease…", icon: "exclamationmark.shield",
                                              enabled: canMoveBranches) {
                showActions(RevisionPoint(branch), preferred: .forcePush)
            })
        }
        if !snapshot.remotes.isEmpty {
            sensitive.append(WorkspaceCommand("Delete Remote Tag…", icon: "tag.slash", enabled: canMoveBranches) {
                remoteTagReview = RemoteTagReview(root: tab.root, remotes: snapshot.remotes, preferredTag: nil)
            })
        }
        let filter = WorkspaceCommand("Filter References", icon: "line.3.horizontal.decrease", run: focusReferenceFilter)
        return RepositoryActionsDropdown(commands: conflictCommands + gitCommands + [filter], sensitive: sensitive) { action in
            closeDropdown()
            action.run()
        }
    }

    private var gitCommands: [WorkspaceCommand] {
        [
            WorkspaceCommand("Undo", icon: "arrow.uturn.backward", enabled: valid(tab.switchUndo)) {
                if let step = tab.switchUndo { performBranchAction(step.action) }
            },
            WorkspaceCommand("Redo", icon: "arrow.uturn.forward", enabled: valid(tab.switchRedo)) {
                if let step = tab.switchRedo { performBranchAction(step.action) }
            },
            WorkspaceCommand("New Branch…", icon: "arrow.triangle.branch", enabled: canMoveBranches && current != nil) {
                if let current { nameBranch(.create(current)) }
            },
            WorkspaceCommand("Branch Actions…", icon: "point.topleft.down.to.point.bottomright.curvepath", enabled: canMoveBranches && current != nil) {
                if let current { showActions(RevisionPoint(current)) }
            },
            WorkspaceCommand("Merge Branches…", icon: RevisionOperation.merge.icon,
                             enabled: canMoveBranches && snapshot.canMergeBranches(), run: mergeFromSelection),
            WorkspaceCommand("Create Tag…", icon: "tag", enabled: canTagHead, run: tagHead),
            WorkspaceCommand("Stash", icon: "tray.and.arrow.down",
                             enabled: canMoveBranches && !snapshot.repository.changes.isEmpty && !hasConflicts) {
                performBranchAction(.stash)
            },
            WorkspaceCommand("Pop Latest Stash", icon: "tray.and.arrow.up",
                             enabled: canMoveBranches && !snapshot.stashes.isEmpty && !hasConflicts) {
                if let latest = snapshot.stashes.first { performBranchAction(.stashEntry(.pop, latest)) }
            },
            WorkspaceCommand("Fetch All Remotes", icon: "arrow.down.to.line", enabled: canChangeBranch, keywords: "git sync") {
                performBranchAction(.fetch)
            },
            WorkspaceCommand("Refresh Repository", icon: "arrow.clockwise", enabled: canChangeBranch, run: model.refresh),
            WorkspaceCommand("Open in Terminal", icon: "terminal", keywords: "shell command line", run: openTerminal),
            WorkspaceCommand("Reveal Repository in Finder", icon: "folder") {
                NSWorkspace.shared.activateFileViewerSelecting([tab.root])
            },
            WorkspaceCommand("Copy Repository Path", icon: "document.on.document") { copyGitText(tab.root.path) }
        ]
    }

    private var conflictCommands: [WorkspaceCommand] {
        snapshot.repository.integration == nil ? [] : [
            WorkspaceCommand("Resolve Merge Conflicts…", icon: "exclamationmark.triangle", trailingText: "⌥⌘M") { openConflicts() }
        ]
    }

    private var workspaceCommands: [WorkspaceCommand] {
        let head = snapshot.repository.headID
        return conflictCommands + [
            WorkspaceCommand("Open TruGit Settings…", icon: "gearshape", trailingText: "⌘,",
                             keywords: "preferences appearance accounts themes avatars") { settings.open() },
            WorkspaceCommand("Show Changes", icon: "square.and.pencil", trailingText: "⌘1",
                             keywords: "status WIP uncommitted working tree") { navigate(to: .changes) },
            WorkspaceCommand("Show History", icon: "clock.arrow.circlepath", trailingText: "⌘2",
                             keywords: "log graph commits") { navigate(to: .history) },
            WorkspaceCommand("Show Pull Requests", icon: "arrow.triangle.pull", trailingText: "⌘3",
                             keywords: "PR reviews") { navigate(to: .pullRequests) },
            WorkspaceCommand("Pull", icon: "arrow.down", enabled: canPullCurrentBranch,
                             trailingText: "⇧⌘L", detail: pullDetail, keywords: "sync from upstream fast forward",
                             run: pullCurrentBranch),
            WorkspaceCommand("Push", icon: "arrow.up", enabled: canPushSelectedBranch,
                             trailingText: "⌘P", detail: pushDetail, keywords: "publish",
                             run: pushSelectedBranch),
            WorkspaceCommand("Switch Repository", icon: "square.stack.3d.up", trailingText: "⌥⌘P",
                             keywords: "workspace group tab") { showDropdown(.repositories) },
            WorkspaceCommand("Jump to Latest Commit", icon: "scope", enabled: head != nil,
                             keywords: "HEAD tip current branch") {
                if let head { showCommit(head) }
            },
            WorkspaceCommand("Search Commit Messages", icon: "magnifyingglass") { searching = true },
            WorkspaceCommand("Filter References", icon: "line.3.horizontal.decrease", trailingText: "⌘F", run: focusReferenceFilter),
            WorkspaceCommand("Copy Branch Name", icon: "document.on.document", enabled: current != nil,
                             keywords: "clipboard current branch") {
                if let current { copyGitText(current.name) }
            },
            WorkspaceCommand("Copy HEAD Commit SHA", icon: "number", enabled: head != nil, keywords: "hash id clipboard") {
                if let head { copyGitText(head) }
            },
            WorkspaceCommand("Add Repository…", icon: "folder.badge.plus", enabled: canChangeBranch,
                             trailingText: "⌘O", keywords: "open local folder", run: model.openRepository),
            WorkspaceCommand("Clone Repository…", icon: "arrow.down.to.line", enabled: canChangeBranch,
                             keywords: "remote URL", run: model.showCloneSheet)
        ] + gitCommands
    }

    private var repositoryCommands: [WorkspaceCommand] {
        model.tabs.filter { $0.id != tab.id }.map { repository in
            let group = model.tabGroups.first { $0.members.contains(repository.id.path) }?.name
            return WorkspaceCommand("Switch to " + repository.title, icon: "folder", id: "repository/" + repository.id.path,
                                    trailingText: group ?? "Repository",
                                    keywords: ["repository", repository.root.path, group].compactMap { $0 }.joined(separator: " ")) {
                model.selectTab(repository.id)
            }
        }
    }

    private func showCommit(_ id: String) {
        navigate(to: .history)
        tab.commitJump = CommitJump(commitID: id)
    }

    private func mergeFromSelection() {
        if let selectedReference, tab.historySelection == .commit(selectedReference.commitID),
           snapshot.canMergeBranches(from: selectedReference) {
            showMerge(from: selectedReference)
        } else {
            showMerge()
        }
    }

    private func openTerminal() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { return }
        NSWorkspace.shared.open([tab.root], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    private func setSidebarExpanded(_ expanded: Bool) {
        withAnimation(WorkspaceMotion.panel(reduceMotion: reduceMotion)) { sidebarExpanded = expanded }
    }

    private func focusReferenceFilter() {
        if tab.selection == .pullRequests { navigate(to: .history) }
        if !sidebarExpanded { setSidebarExpanded(true) }
        referenceFocusRequest = UUID()
    }

    private var canTagHead: Bool { canMoveBranches && snapshot.repository.headID != nil }

    private func tagHead() {
        guard canTagHead, let head = snapshot.repository.headID else { return }
        tagTarget = current.map(RevisionPoint.init) ?? RevisionPoint(commit: head)
    }

    private var toolbarPushBranch: RepositoryReference? {
        if let ref = selectedReference, ref.kind == .local, tab.historySelection != .workInProgress { return ref }
        return current
    }

    private var canPullCurrentBranch: Bool { canMoveBranches && current?.upstreamID != nil }
    private var canPushSelectedBranch: Bool { canMoveBranches && toolbarPushBranch != nil }

    private var pullDetail: String {
        guard let current else { return "Check out a local branch first" }
        guard let upstream = current.upstreamTarget else { return "No upstream for " + current.name }
        return "Fast-forward · " + upstream.displayName + " → " + current.name
    }

    private var pushDetail: String {
        guard let branch = toolbarPushBranch else { return pushHelp(for: nil) }
        if let upstream = branch.remoteUpstream {
            return "Force with lease · " + branch.name + " → " + upstream.displayName
        }
        if let remote = automaticPublishRemote(for: branch) {
            return "Publish · " + branch.name + " → " + remote + "/" + branch.name
        }
        return (snapshot.remotes.isEmpty ? "Set up a remote for " : "Choose a remote for ") + branch.name
    }

    private func pushSelectedBranch() {
        if let branch = toolbarPushBranch { requestPush(branch) }
    }

    private func pullCurrentBranch() {
        guard canPullCurrentBranch, let current else { return }
        performBranchAction(.pull(current))
    }

    private func pushHelp(for branch: RepositoryReference?) -> String {
        if snapshot.repository.headID == nil && branch == nil { return "Create the first commit to push this branch" }
        guard let branch else { return "Select a local branch to push" }
        if let upstream = branch.remoteUpstream {
            return "Force push “" + branch.name + "” to " + upstream.displayName + " with lease (⌘P)"
        }
        if let remote = automaticPublishRemote(for: branch) { return "Publish “" + branch.name + "” to " + remote }
        return "Choose a remote to publish “" + branch.name + "”"
    }

    private func automaticPublishRemote(for branch: RepositoryReference) -> String? {
        guard branch.upstreamID == nil, snapshot.remotes.count == 1 else { return nil }
        return snapshot.remotes.first
    }

    private func requestPush(_ branch: RepositoryReference) {
        guard canMoveBranches, branch.kind == .local else { return }
        if branch.remoteUpstream != nil {
            performBranchAction(.push(branch, expectedRemoteTip: snapshot.forcePushTarget(for: branch)?.commitID))
        } else if let remote = automaticPublishRemote(for: branch) {
            performBranchAction(.publish(branch, remote: remote))
        } else {
            publishBranch = branch
        }
    }

    private func valid(_ step: SwitchStep?) -> Bool {
        canMoveBranches && step != nil && step?.from == snapshot.repository.branch && step?.head == snapshot.repository.headID
    }

    private func barLabel(_ title: String, _ symbol: String, showsTitle: Bool = false) -> some View {
        HStack(spacing: zoom(5)) {
            Image(systemName: symbol)
                .font(.system(size: zoom(13), weight: .medium))
                .accessibilityHidden(true)
            if showsTitle { Text(title).font(zoom.font(.caption).weight(.medium)).lineLimit(1) }
        }
        .padding(.horizontal, zoom(6))
        .frame(minWidth: zoom(27), minHeight: zoom(28))
        .contentShape(Rectangle())
    }

    private func barButton(_ title: String, _ symbol: String, _ help: String, enabled: Bool = true,
                           showsTitle: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { barLabel(title, symbol, showsTitle: showsTitle) }
            .buttonStyle(WorkspaceToolbarButtonStyle())
            .accessibilityLabel(title).disabled(!enabled).help(help)
    }

    private var hasConflicts: Bool {
        snapshot.repository.changes.contains { $0.staged == .conflict }
    }

    private var canMoveBranches: Bool {
        canChangeBranch && snapshot.repository.integration == nil && tab.pendingCommitBatch == nil
    }

    private var namingBranch: Binding<Bool> {
        Binding(get: { branchDraft != nil }, set: { if !$0 { branchDraft = nil } })
    }

    private var trimmedBranchName: String {
        newBranchName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var branchNameTaken: Bool {
        snapshot.references.contains { $0.kind == .local && $0.name == trimmedBranchName }
    }

    private func nameBranch(_ draft: BranchDraft) {
        newBranchName = draft.suggestedName
        branchDraft = draft
    }

    @ViewBuilder
    private func diffView(_ diff: DiffSelection) -> some View {
        if diff.request.source == .workingTree(.conflict), let integration = snapshot.repository.integration {
            ConflictDiffView(request: diff.request, integration: integration, branch: snapshot.repository.branch,
                             snapshotID: snapshot.worktreeRevision, busy: !canChangeBranch,
                             save: { performBranchAction(.resolve($0, $1)) }, close: { tab.diff = nil })
                .id(diff.request.id)
        } else {
            DiffView(selection: diff, snapshotID: snapshot.worktreeRevision, chooseSource: chooseDiffSource, close: { tab.diff = nil })
                .id(diff.request.id)
        }
    }

    @ViewBuilder
    private var detail: some View {
        if tab.selection == .changes {
            changesWorkspace
        } else {
            HistoryView(snapshot: snapshot, resetSidebarWidth: { sidebarWidth = Self.defaultSidebarWidth },
                        pins: pinnedBranches, togglePin: toggleBranchPin,
                        selectedReference: selectedReference, pendingCommitBatch: tab.pendingCommitBatch, resumeBatchReview: resumeBatchReview, selection: $tab.historySelection,
                        maximum: $tab.historyPageLimit, jump: $tab.commitJump, worktreeFileCommit: tab.worktreeFileCommit, onSelectReference: selectReference, onCheckout: checkout, onTrack: { nameBranch(.track($0)) }, onPush: requestPush, onDrop: proposeDrop, openBatch: { commitBatch = $0 }, openActions: { source, preferred in showActions(source, preferred: preferred) }, createTag: { tagTarget = $0 }, canAct: canMoveBranches, referenceMenu: referenceActions, deletionChoices: deletionChoices, requestDelete: { deleting = $0 },
                        selectStash: selectStash, stashMenuItems: stashMenuItems, revealStashBase: revealStashBase,
                        revealingStash: stashRevealRequest?.id, showsDiff: tab.diff != nil,
                        activeDiffPath: tab.diff?.request.path, backToHistory: { tab.diff = nil },
                        center: { if let diff = tab.diff { diffView(diff) } },
                        worktree: { worktreePanel }) { source, file in
                let request = DiffRequest(root: tab.root, path: file.path,
                                          originalPath: file.originalPath, source: source)
                tab.diff = DiffSelection(request: request, sources: [source])
            }
        }
    }

    private var changesWorkspace: some View {
        GeometryReader { geometry in
            let available = geometry.size.width / zoom.scale
            let limits = CGFloat(220)...max(220, available - 220)
            let width = min(limits.upperBound, max(limits.lowerBound, draggingChangesInspector ?? changesInspectorWidth))
            HStack(spacing: 0) {
                Group {
                    if let diff = tab.diff {
                        diffView(diff)
                    } else if snapshot.repository.changes.isEmpty {
                        ContentUnavailableView("No Local Changes", systemImage: "checkmark.circle",
                                               description: Text("Changes in this worktree will appear here."))
                    } else {
                        ContentUnavailableView("Select a File", systemImage: "doc.text.magnifyingglass",
                                               description: Text("Select a changed file to review its diff."))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                WidthDivider(label: "Changes inspector width", width: width, limits: limits, growsLeft: true) { proposed, finished in
                    if finished { changesInspectorWidth = proposed; draggingChangesInspector = nil }
                    else { draggingChangesInspector = proposed }
                }
                .frame(width: zoom(8))
                worktreePanel.frame(width: zoom(width)).frame(maxHeight: .infinity)
            }
        }
        .background(theme.workspace.history)
    }

    private var worktreePanel: some View {
        WorktreePanel(repository: snapshot.repository, branchColor: snapshot.colors.currentBranchColor(using: theme),
                      draft: $tab.commitDraft, branch: current, remotes: snapshot.remotes,
                      canCombine: canMoveBranches && (current != nil || snapshot.repository.headID == nil),
                      busy: !canChangeBranch,
                      canPush: canMoveBranches && current != nil, pushHelp: pushHelp(for: current),
                      push: { if let current { requestPush(current) } }, openChange: openWorkingTreeDiff,
                      perform: { performBranchAction(.worktree($0)) }, activeDiff: tab.diff?.request)
            .background(theme.workspace.sidebar)
    }

    private func openWorkingTreeDiff(_ change: FileChange, preferred: DiffRequest.Source?) {
        if snapshot.repository.integration != nil, change.staged == .conflict || change.workingTree == .conflict {
            openConflicts(path: change.path)
            return
        }
        var sources: [DiffRequest.Source] = []
        if let staged = change.staged, staged != .conflict {
            sources.append(.staged)
        }
        if let status = change.workingTree {
            sources.append(.workingTree(status))
        }
        guard let source = preferred.flatMap({ sources.contains($0) ? $0 : nil }) ?? sources.last else { return }

        let request = DiffRequest(root: tab.root, path: change.path, originalPath: change.originalPath, source: source)
        tab.diff = DiffSelection(request: request, sources: sources)
    }

    private func chooseDiffSource(_ source: DiffRequest.Source) {
        guard let diff = tab.diff, diff.request.source != source else { return }
        let current = diff.request
        let request = DiffRequest(root: current.root, path: current.path,
                                  originalPath: current.originalPath, source: source)
        tab.diff = DiffSelection(request: request, sources: diff.sources)
    }

    private var selectedReference: RepositoryReference? {
        guard case .reference(let id) = tab.selection else { return nil }
        return snapshot.references.first { $0.id == id }
    }

    private func sidebar(compactNavigation: Bool) -> some View {
        let query = tab.referenceFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        let pinIDs = Set(pinnedBranches.map(\.id))
        let matches = snapshot.sidebarReferences.mapValues { badges in
            badges.filter {
                query.isEmpty || $0.name.localizedStandardContains(query) || $0.reference.name.localizedStandardContains(query)
                    || $0.remotes.contains { $0.name.localizedStandardContains(query) }
            }
        }
        let pinned = ([RepositoryReference.Kind.local, .remote].flatMap { matches[$0] ?? [] })
            .filter { pinIDs.contains($0.id) }.sorted { branchOrder.precedes($0.name, $1.name) }

        return VStack(spacing: 0) {
            referenceSearch(compact: compactNavigation)
            workspaceNavigation(compact: compactNavigation)
                .padding(.horizontal, zoom(5)).padding(.bottom, zoom(10))
                .frame(maxWidth: .infinity)
            theme.workspace.divider.frame(height: 1)

            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: zoom(2)) {
                    if !pinned.isEmpty {
                        sidebarGroup("Pinned Branches", count: pinned.count, compactTitle: "Pinned",
                                     expanded: referenceExpansion("pinned-branches", isFiltering: !query.isEmpty)) {
                            ForEach(pinned) { badge in referenceLabel(badge, pinned: true) }
                        }
                    }
                    ForEach([RepositoryReference.Kind.local, .remote], id: \.self) { kind in
                        let branches = (matches[kind] ?? []).filter { !pinIDs.contains($0.id) }
                        if query.isEmpty || !branches.isEmpty {
                            referenceGroup(kind, badges: branches, isFiltering: !query.isEmpty)
                        }
                    }
                    theme.workspace.divider.frame(height: 1).padding(.vertical, zoom(10))
                    sidebarGroup("Worktrees", count: snapshot.worktrees.count, expanded: sectionExpansion("worktrees")) {
                        ForEach(snapshot.worktrees) { item in
                            let active = item.id == tab.root
                            Button { model.switchWorktree(to: item.id, in: tab) } label: {
                                sidebarRowLabel(item.branch, icon: "externaldrive") {
                                    if active {
                                        sidebarStatusIcon("checkmark.circle.fill", color: theme.workspace.accent)
                                    } else if item.isPrunable {
                                        sidebarStatusIcon("exclamationmark.triangle", color: .secondary)
                                    }
                                }
                                .modifier(WorkspaceRowSurface(current: active))
                            }
                            .buttonStyle(.plain)
                            .disabled(item.isPrunable || !canChangeBranch)
                            .accessibilityLabel(item.branch + ", Worktree")
                            .accessibilityAddTraits(active ? .isSelected : [])
                            .help(item.isPrunable ? "Unavailable worktree: " + item.id.path : item.id.path)
                            .appContextMenu {
                                if let ref = snapshot.references.first(where: { $0.kind == .local && $0.name == item.branch }) {
                                    ref.copyNameItem
                                    deletionMenu(ref)
                                }
                            }
                        }
                    }
                    sidebarGroup("Stashes", count: snapshot.stashes.count, expanded: sectionExpansion("stashes")) {
                        ForEach(snapshot.stashes, id: \.self) { stash in
                            let selected = tab.historySelection == .stash(stash.id)
                            Button { selectStash(stash) } label: {
                                sidebarRowLabel(stash.displayName, icon: "tray.full") {}
                                    .modifier(WorkspaceRowSurface(selected: selected))
                            }.buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : []).help(stash.displayName)
                            .appContextMenu {
                                AppMenuItem("Reveal Base Commit", systemImage: "scope") { revealStashBase(stash) }
                                AppMenuItem.divider
                                StashMenuItem.appMenuItems(stashMenuItems(stash))
                            }
                        }
                    }
                    let tags = matches[.tag] ?? []
                    if !tags.isEmpty || query.isEmpty {
                        referenceGroup(.tag, badges: tags, isFiltering: !query.isEmpty)
                    }
                    if !query.isEmpty && matches.values.allSatisfy(\.isEmpty) {
                        Text("No matching branches or tags.")
                            .font(zoom.font(.caption))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, zoom(8))
                    }
                }
                .font(.system(size: zoom(12.5)))
                .padding(.horizontal, zoom(4))
                .padding(.top, zoom(4))
                .padding(.bottom, zoom(10))
            }

            sidebarFooter
        }
        .background { chromeBackground(theme.workspace.sidebar) }
    }

    private var sidebarFooter: some View {
            Label(tab.root.lastPathComponent, systemImage: tab.root == tab.id ? "folder" : "externaldrive")
            .font(zoom.font(.caption2))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, zoom(16))
            .padding(.vertical, zoom(10))
            .background(theme.workspace.history.opacity(0.35))
            .overlay(alignment: .top) {
                Rectangle().fill(theme.workspace.divider.opacity(0.7)).frame(height: 1)
            }
            .help(snapshot.repository.root.path)
    }

    private func selectStash(_ stash: GitStash) {
        tab.diff = nil
        tab.selection = .history
        tab.commitJump = nil
        stashRevealRequest = nil
        tab.historySelection = .stash(stash.id)
    }

    private func revealStashBase(_ stash: GitStash) {
        selectStash(stash)
        stashRevealRequest = stash
    }

    private func resolveStashReveal(_ stash: GitStash) async {
        let root = tab.root
        defer { if !Task.isCancelled { stashRevealRequest = nil } }
        do {
            let reachable = try await GitHistory.canRevealCommit(stash.baseCommitID, head: snapshot.repository.headID, in: root)
            guard !Task.isCancelled, tab.root == root, tab.historySelection == .stash(stash.id) else { return }
            if reachable {
                tab.commitJump = CommitJump(commitID: stash.baseCommitID, preservesSelection: true)
            } else {
                stashRevealError = "The base commit is outside this repository’s history. You can still inspect the stash."
            }
        } catch {
            guard !Task.isCancelled, tab.root == root else { return }
            stashRevealError = error.localizedDescription
        }
    }

    private func stashMenuItems(_ stash: GitStash) -> [StashMenuItem] {
        let canApply = canMoveBranches && !hasConflicts
        return [
            StashMenuItem(title: "Apply Stash", systemImage: "tray.and.arrow.down", isEnabled: canApply) {
                performBranchAction(.stashEntry(.apply, stash))
            },
            StashMenuItem(title: "Pop Stash", systemImage: "tray.and.arrow.up", isEnabled: canApply) {
                performBranchAction(.stashEntry(.pop, stash))
            },
            StashMenuItem(title: "Delete Stash…", systemImage: "trash", isEnabled: canChangeBranch, isDestructive: true) {
                stashToDelete = stash
            },
        ]
    }

    @ViewBuilder
    private func sidebarGroup<Rows: View>(_ title: String, count: Int, compactTitle: String? = nil,
                                          expanded: Binding<Bool>, @AppMenuBuilder headerMenu: @escaping () -> [AppMenuItem] = { [] },
                                          @ViewBuilder rows: () -> Rows) -> some View {
        Button {
            withAnimation(WorkspaceMotion.panel(reduceMotion: reduceMotion)) { expanded.wrappedValue.toggle() }
        } label: {
            HStack(spacing: zoom(7)) {
                if !expanded.wrappedValue {
                    Image(systemName: "chevron.right")
                        .font(.system(size: zoom(8), weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text((compactTitle ?? title).uppercased()).tracking(zoom(0.8)).lineLimit(1)
                Spacer(minLength: zoom(4))
                Text(count, format: .number)
                    .font(.system(size: zoom(10.5), design: .monospaced))
            }
            .font(.system(size: zoom(10.5), weight: .medium))
            .foregroundStyle(Color.primary.opacity(0.5))
            .padding(.horizontal, zoom(7)).frame(height: zoom(25))
            .modifier(WorkspaceRowSurface())
        }
        .buttonStyle(.plain).padding(.top, zoom(9))
        .accessibilityLabel(title + ", " + String(count))
        .accessibilityValue(expanded.wrappedValue ? "Expanded" : "Collapsed")
        .appContextMenu { headerMenu() }
        if expanded.wrappedValue { rows() }
    }

    private var workspaceMode: RepositorySelection {
        switch tab.selection {
        case .changes: .changes
        case .pullRequests: .pullRequests
        default: .history
        }
    }

    private func navigate(to selection: RepositorySelection) {
        resolvingConflicts = false
        if selection == .history, tab.historySelection?.stashID != nil {
            if let head = snapshot.repository.headID { tab.commitJump = CommitJump(commitID: head) }
            else { tab.showWorkInProgress() }
        }
        tab.selection = selection
        tab.diff = nil
    }

    private func workspaceNavigation(compact: Bool) -> some View {
        HStack(spacing: zoom(2)) {
            workspaceSegment("Changes", icon: "square.and.pencil", selection: .changes, compact: compact)
                .keyboardShortcut("1")
            workspaceSegment("Commits", icon: "clock.arrow.circlepath", selection: .history, compact: compact)
                .keyboardShortcut("2")
            workspaceSegment("Pull Requests", icon: "arrow.triangle.pull", selection: .pullRequests, compact: compact)
                .keyboardShortcut("3")
        }
        .padding(zoom(2))
        .background(theme.workspace.input, in: RoundedRectangle(cornerRadius: zoom(7)))
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: workspaceMode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Workspace")
    }

    private var openPullCount: Int? {
        guard pullMonitor.showBadge else { return nil }
        let repos = pullMonitor.repositories(for: tab.root)
        let selected = selectedPullRepo.flatMap { repos.contains($0) ? $0 : nil }
        guard let repo = linkedPull?.repository ?? selected ?? repos.first,
              let count = pullMonitor.openCount(for: repo), count > 0 else { return nil }
        return count
    }

    private func workspaceSegment(_ title: String, icon: String, selection: RepositorySelection, compact: Bool) -> some View {
        let selected = workspaceMode == selection
        let count = selection == .pullRequests ? openPullCount : nil
        let countLabel = count.map { $0 == 1 ? "1 open pull request" : "\($0) open pull requests" } ?? ""
        return Button { navigate(to: selection) } label: {
            HStack(spacing: zoom(3)) {
                if compact {
                    Image(systemName: icon).frame(width: zoom(25))
                } else if count != nil {
                    ViewThatFits(in: .horizontal) {
                        Text(title).fixedSize()
                        Text("PRs").fixedSize()
                    }
                } else {
                    Text(title).lineLimit(1).minimumScaleFactor(0.76)
                }
                if let count {
                    Text(count > 999 ? "999+" : String(count))
                        .font(.system(size: zoom(10), weight: .semibold).monospacedDigit())
                        .padding(.horizontal, zoom(4))
                        .frame(minWidth: zoom(16), minHeight: zoom(16))
                        .background(theme.workspace.accent.opacity(0.22), in: Capsule())
                        .fixedSize()
                }
            }
            .padding(.trailing, count == nil ? 0 : zoom(3))
            .frame(maxWidth: compact ? nil : .infinity)
            .font(.system(size: zoom(11.5), weight: selected ? .medium : .regular))
            .foregroundStyle(selected ? .primary : .secondary)
            .frame(height: zoom(24))
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: zoom(5))
                        .fill(theme.workspace.segmentActive)
                        .matchedGeometryEffect(id: "workspaceSelection", in: workspaceSelection)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(countLabel)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(count == nil ? title : countLabel)
    }

    private func sidebarRowLabel<Accessory: View>(_ title: String, icon: String,
                                                  @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: zoom(8)) {
            Image(systemName: icon)
                .font(.system(size: zoom(12), weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: zoom(15)).accessibilityHidden(true)
            Text(title).lineLimit(1)
            Spacer(minLength: 0)
            accessory()
        }
        .padding(.horizontal, zoom(7))
        .frame(minHeight: zoom(26))
    }

    private func sidebarStatusIcon(_ symbol: String, color: Color) -> some View {
        Image(systemName: symbol).font(zoom.font(.caption))
            .foregroundStyle(color).frame(width: zoom(20))
            .accessibilityHidden(true)
    }

    private func referenceSearch(compact: Bool) -> some View {
        HStack(spacing: zoom(5)) {
            referenceFilterField(compact: compact)
            AppMenu {
                for order in SidebarBranchOrder.allCases {
                    AppMenuItem("Name " + order.label, isSelected: branchOrder == order) { branchOrder = order }
                }
            } label: {
                Image(systemName: branchOrder == .ascending ? "arrow.up" : "arrow.down")
                    .font(.system(size: zoom(11)))
                    .foregroundStyle(.secondary)
            }
            .fixedSize()
            .frame(minWidth: zoom(23), minHeight: zoom(28))
            .modifier(WorkspaceRowSurface())
            .accessibilityLabel("Sort branches")
            .accessibilityValue(branchOrder.label)
            .help("Sort branches by name")
        }
        .padding(.horizontal, zoom(5))
        .padding(.top, zoom(11))
        .padding(.bottom, zoom(8))
    }

    private func referenceFilterField(compact: Bool) -> some View {
        HStack(spacing: zoom(6)) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField("Filter branches and tags", text: $tab.referenceFilter,
                      prompt: Text(compact ? "Filter refs…" : "Filter branches…"))
                .accessibilityIdentifier("Filter branches and tags")
                .textFieldStyle(.plain)
                .lineLimit(1)
                .focused($filteringReferences)
                .task(id: referenceFocusRequest) {
                    guard referenceFocusRequest != nil else { return }
                    await Task.yield()
                    filteringReferences = true
                    referenceFocusRequest = nil
                }

            if !tab.referenceFilter.isEmpty {
                Button {
                    tab.referenceFilter = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear branch filter")
            } else if !filteringReferences && !compact {
                Text("⌘F").font(zoom.font(.caption2).monospaced()).foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .font(.system(size: zoom(12)))
        .padding(.horizontal, zoom(8))
        .frame(height: zoom(28))
        .background(theme.workspace.input, in: RoundedRectangle(cornerRadius: zoom(6)))
        .overlay {
            RoundedRectangle(cornerRadius: zoom(6))
                .strokeBorder(theme.workspace.divider.opacity(0.75))
                .allowsHitTesting(false)
        }
    }

    private func sectionExpansion(_ key: String, defaultExpanded: Bool = false) -> Binding<Bool> {
        Binding(get: { tab.sidebarSections[key] ?? defaultExpanded },
                set: { tab.sidebarSections[key] = $0 })
    }

    private func referenceExpansion(_ key: String, isFiltering: Bool, defaultExpanded: Bool = true) -> Binding<Bool> {
        let saved = sectionExpansion(key, defaultExpanded: defaultExpanded)
        return Binding {
            isFiltering ? !collapsedSearchGroups.contains(key) : saved.wrappedValue
        } set: { expanded in
            saved.wrappedValue = expanded
            if isFiltering {
                if expanded { collapsedSearchGroups.remove(key) }
                else { collapsedSearchGroups.insert(key) }
            }
        }
    }

    private func referenceGroup(_ kind: RepositoryReference.Kind, badges: [GraphReferenceBadge],
                                isFiltering: Bool) -> some View {
        let isExpanded = referenceExpansion(kind.prefix, isFiltering: isFiltering, defaultExpanded: kind != .remote)
        let compactTitle = switch kind {
        case .local: "Local"
        case .remote: snapshot.remotes.count == 1 ? "Remote · " + snapshot.remotes[0] : "Remote"
        case .tag: "Tags"
        }
        return sidebarGroup(kind == .tag ? "Tags" : kind.label,
                            count: badges.count, compactTitle: compactTitle, expanded: isExpanded, headerMenu: {
            if kind == .tag {
                AppMenuItem("Create Tag…", systemImage: "tag", isEnabled: canTagHead, action: tagHead)
            }
        }) {
            if kind == .tag {
                ForEach(badges) { badge in referenceLabel(badge) }
            } else {
                let current = kind == .local ? snapshot.repository.branch : nil
                let rows = SidebarBranchRow.visibleRows(badges, currentBranch: current, order: branchOrder) { path in
                    branchFolderExpansion(path, kind: kind, isFiltering: isFiltering).wrappedValue
                }
                ForEach(rows) { row in
                    switch row {
                    case .branch(let badge, let name, let depth):
                        referenceLabel(badge, displayName: name)
                            .padding(.leading, branchIndent(depth))
                    case .folder(let folder):
                        branchFolderLabel(folder, kind: kind, isFiltering: isFiltering)
                    }
                }
            }
        }
    }

    private func branchFolderExpansion(_ path: String, kind: RepositoryReference.Kind, isFiltering: Bool) -> Binding<Bool> {
        referenceExpansion(SidebarBranchRow.folderKey(path, kind: kind), isFiltering: isFiltering)
    }

    private func branchIndent(_ depth: Int) -> CGFloat {
        zoom(CGFloat(min(depth, 5)) * 12)
    }

    private func branchFolderLabel(_ folder: SidebarBranchRow.Folder, kind: RepositoryReference.Kind, isFiltering: Bool) -> some View {
        let expanded = branchFolderExpansion(folder.path, kind: kind, isFiltering: isFiltering)
        let containsHiddenCurrent = folder.containsCurrentBranch && !expanded.wrappedValue
        let hiddenBehindCount = expanded.wrappedValue ? 0 : folder.behindBranchCount
        let status = hiddenBehindCount == 1 ? "1 branch behind" : "\(hiddenBehindCount) branches behind"
        let expansionStatus = expanded.wrappedValue ? "Expanded" : "Collapsed"
        let accessibilityStatus = hiddenBehindCount > 0 ? expansionStatus + ", " + status : expansionStatus
        return Button {
            withAnimation(WorkspaceMotion.panel(reduceMotion: reduceMotion)) { expanded.wrappedValue.toggle() }
        } label: {
            HStack(spacing: zoom(6)) {
                Image(systemName: expanded.wrappedValue ? "chevron.down" : "chevron.right")
                    .font(.system(size: zoom(8), weight: .semibold)).frame(width: zoom(9)).foregroundStyle(.tertiary)
                Image(systemName: "folder").font(.system(size: zoom(12)))
                    .foregroundStyle(.secondary).frame(width: zoom(14))
                Text(verbatim: folder.name + "/").lineLimit(1)
                Spacer(minLength: zoom(2))
                Text(folder.count.formatted())
                    .font(.system(size: zoom(10.5), design: .monospaced))
                    .foregroundStyle(.secondary)
                if hiddenBehindCount > 0 { sidebarStatusIcon("arrow.down", color: .secondary) }
                if containsHiddenCurrent {
                    sidebarStatusIcon("checkmark.circle.fill", color: theme.workspace.accent)
                }
            }
            .foregroundStyle(containsHiddenCurrent ? theme.workspace.accent : Color.primary.opacity(0.9))
            .padding(.horizontal, zoom(7))
            .frame(height: zoom(29))
            .modifier(WorkspaceRowSurface())
        }
        .buttonStyle(.plain)
        .padding(.leading, branchIndent(folder.depth))
        .accessibilityIdentifier((kind == .remote ? "remote-branch-folder-" : "branch-folder-") + folder.path)
        .accessibilityLabel(folder.name + ", " + String(folder.count))
        .accessibilityValue(accessibilityStatus)
        .help(hiddenBehindCount > 0 ? folder.path + " · " + status : folder.path)
    }

    private func referenceLabel(_ badge: GraphReferenceBadge, displayName: String? = nil, pinned: Bool = false) -> some View {
        let ref = badge.reference
        let isCurrent = snapshot.isCheckedOut(ref)
        let selected = tab.selection == .reference(ref.id)
        return HStack(spacing: zoom(2)) {
            branchRowLabel(badge, displayName: displayName, isCurrent: isCurrent, selected: selected, pinned: pinned)
            if let upstream = snapshot.incomingUpstream(for: ref) {
                upstreamStatusButton(badge, upstream: upstream)
            }
            if ref.kind != .tag {
                branchPinButton(ref, pinned: pinned)
            }
        }
        .padding(.trailing, zoom(7))
        .modifier(WorkspaceRowSurface(selected: selected, current: isCurrent))
        .onHover { hovered in
            if hovered { hoveredBranchID = ref.id }
            else if hoveredBranchID == ref.id { hoveredBranchID = nil }
        }
    }

    private func branchRowLabel(_ badge: GraphReferenceBadge, displayName: String?,
                                isCurrent: Bool, selected: Bool, pinned: Bool) -> some View {
        let ref = badge.reference
        let location = isCurrent ? "checked-out local branch" : ref.locationLabel
        let icon = ref.kind.icon
        let status = [pinned ? "Pinned" : nil, badge.behindDetail].compactMap { $0 }.joined(separator: ", ")
        let hint = [ref.name, location, badge.behindDetail, String(ref.commitID.prefix(7))]
            .compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: zoom(7)) {
            Image(systemName: icon)
                .font(.system(size: zoom(11), weight: .medium))
                .frame(width: zoom(14))
                .foregroundStyle(selected ? theme.workspace.accent : .secondary)
            Text(verbatim: displayName ?? badge.name)
                .lineLimit(1)
                .truncationMode(pinned ? .middle : .tail)
            Spacer(minLength: 0)
            if isCurrent && pinned {
                Text("HEAD").font(zoom.font(.caption2).monospaced()).foregroundStyle(theme.workspace.accent)
                    .accessibilityHidden(true)
            } else if isCurrent {
                sidebarStatusIcon("checkmark", color: theme.pull.mint)
            }
        }
        .fontWeight(selected ? .medium : .regular)
        .foregroundStyle(selected || isCurrent ? Color.primary : Color.primary.opacity(0.76))
        .padding(.leading, zoom(7))
        .frame(maxWidth: .infinity, minHeight: zoom(30), alignment: .leading)
        .contentShape(Rectangle())
        .modifier(BranchDragControl(reference: ref, repository: tab.root, onSelect: selectReference, onCheckout: checkout, onDrop: proposeDrop))
        .appContextMenu { referenceActions(ref) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ref.name + ", " + location)
        .accessibilityValue(status)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { selectReference(ref) }
        .help(hint)
    }

    private func upstreamStatusButton(_ badge: GraphReferenceBadge, upstream: RepositoryReference) -> some View {
        let focused = tab.selection == .reference(upstream.id)
        let hovered = hoveredBranchID == badge.reference.id
        let tint = snapshot.colors.color(for: badge.reference, using: theme)
        let background = tint.opacity(focused ? 0.22 : hovered ? 0.14 : 0.08)
        return Button { selectReference(upstream) } label: {
            BranchBehindCount(count: badge.behindCount)
                .foregroundStyle(focused ? tint : Color.secondary)
                .padding(.horizontal, zoom(5))
                .frame(minWidth: zoom(26), minHeight: zoom(18))
                .background(background, in: RoundedRectangle(cornerRadius: zoom(4)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Show upstream for " + badge.name)
        .accessibilityValue(badge.behindDetail ?? "")
        .help("Show " + upstream.name + " in the graph")
    }

    private func branchPinButton(_ branch: RepositoryReference, pinned: Bool) -> some View {
        let visible = pinned || hoveredBranchID == branch.id
        return Button { toggleBranchPin(branch) } label: {
            Image(systemName: pinned ? "pin.fill" : "pin")
                .font(zoom.font(.caption2).weight(.semibold))
                .foregroundStyle(pinned ? theme.workspace.accent : .secondary)
                .frame(width: zoom(20), height: zoom(22))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(visible)
        .accessibilityHidden(!visible)
        .accessibilityLabel((pinned ? "Unpin " : "Pin ") + branch.name)
        .help(pinned ? "Unpin branch" : "Pin branch")
    }

    private func selectReference(_ reference: RepositoryReference) {
        tab.selectReference(reference)
    }

    private func checkout(_ reference: RepositoryReference) {
        guard canMoveBranches else { return }
        if let local = snapshot.checkoutBranch(for: reference) {
            if snapshot.isCheckedOut(local) { selectReference(local) }
            else { performBranchAction(.switchTo(local.name)) }
        } else if reference.kind == .remote {
            let name = snapshot.newLocalName(for: reference)
            performBranchAction(reference.remoteTarget == nil ? .createAndSwitch(name: name, start: reference) : .track(name: name, remote: reference))
        }
    }

    private func pickMoreCommits(_ batch: CommitBatch) {
        tab.pendingCommitBatch = batch
        tab.diff = nil
        tab.commitJump = nil
        tab.historySelection = nil
        commitBatch = nil
        revisionReview = nil
    }

    private func resumeBatchReview() {
        commitBatch = tab.pendingCommitBatch
        tab.pendingCommitBatch = nil
    }

    private func proposeDrop(_ drag: BranchDrag, onto target: RevisionPoint) -> Bool {
        guard canMoveBranches, drag.repository == tab.root, drag.canDrop(on: target) else { return false }
        if drag.commits.count > 1 {
            guard target.isLocal else { return false }
            let locals = snapshot.references.filter { $0.kind == .local }.map(RevisionPoint.init)
            commitBatch = CommitBatch(commits: drag.commits, target: target, localBranches: locals)
            return true
        }
        showActions(drag.source, target: target, preferred: drag.source.reference == nil ? .cherryPick : (drag.source.isLocal && target.isRemote ? .push : nil))
        return true
    }

    private func showMerge(from source: RepositoryReference? = nil) {
        guard canMoveBranches, snapshot.canMergeBranches(from: source) else { return }
        mergeReview = BranchMergeReview(branches: snapshot.references, source: source, destination: current)
    }

    private func showActions(_ source: RevisionPoint, target: RevisionPoint? = nil, preferred: RevisionOperation? = nil) {
        guard canMoveBranches else { return }
        if preferred == .merge, target == nil, let reference = source.reference, reference.kind != .tag {
            showMerge(from: reference)
            return
        }
        var targets = snapshot.references.map(RevisionPoint.init)
        if let target, !targets.contains(where: { $0.id == target.id }) { targets.insert(target, at: 0) }
        if preferred == .forcePush {
            guard let branch = source.reference, let upstream = snapshot.forcePushTarget(for: branch) else { return }
            revisionReview = RevisionReview(source: source, initialTarget: RevisionPoint(upstream), targets: targets, preferred: .forcePush)
            return
        }
        let upstream = targets.first { $0.id == source.reference?.upstreamID && source.reference?.pushUpstream != nil }
        let prefersUpstream = preferred?.pushes == true || (preferred == nil && source.reference?.id == current?.id)
        guard let destination = target ?? (prefersUpstream ? upstream : nil)
                ?? current.map(RevisionPoint.init) ?? targets.first(where: \.isLocal) ?? targets.first else { return }
        revisionReview = RevisionReview(source: source, initialTarget: destination, targets: targets, preferred: preferred)
    }

    @AppMenuBuilder
    private func referenceActions(_ reference: RepositoryReference) -> [AppMenuItem] {
        reference.copyNameItem
        if let upstream = snapshot.incomingUpstream(for: reference) {
            AppMenuItem("Show Upstream in Graph", systemImage: "arrow.down.to.line") { selectReference(upstream) }
        }
        if reference.kind != .tag {
            let pinned = pinnedBranches.contains { $0.id == reference.id }
            AppMenuItem(pinned ? "Unpin Branch" : "Pin Branch", systemImage: pinned ? "pin.slash" : "pin") {
                toggleBranchPin(reference)
            }
            AppMenuItem.divider
        }
        if let title = snapshot.switchTitle(for: reference) {
            let checkedOut = snapshot.checkoutBranch(for: reference).map(snapshot.isCheckedOut) == true
            AppMenuItem(title, systemImage: "arrow.triangle.branch", isEnabled: canMoveBranches && !checkedOut) {
                checkout(reference)
            }
        }
        if reference.kind == .local {
            AppMenuItem(reference.remoteUpstream == nil ? "Publish Branch" : "Push Branch",
                        systemImage: "arrow.up.to.line", isEnabled: canMoveBranches) {
                requestPush(reference)
            }
        }
        if reference.kind != .tag {
            AppMenuItem("Merge “" + reference.name + "” into…", systemImage: RevisionOperation.merge.icon,
                        isEnabled: canMoveBranches && snapshot.canMergeBranches(from: reference)) {
                showMerge(from: reference)
            }
        }
        AppMenuItem("Branch Actions…", systemImage: "arrow.triangle.branch", isEnabled: canMoveBranches) {
            showActions(RevisionPoint(reference))
        }
        if snapshot.forcePushTarget(for: reference) != nil {
            AppMenuItem("Force Push with Lease…", systemImage: RevisionOperation.forcePush.icon, isEnabled: canMoveBranches) {
                showActions(RevisionPoint(reference), preferred: .forcePush)
            }
        }
        if let current {
            AppMenuItem("Cherry-pick Tip onto " + current.name + "…", systemImage: "arrow.down.to.line",
                        isEnabled: canMoveBranches && reference.commitID != current.commitID) {
                showActions(RevisionPoint(commit: reference.commitID), target: RevisionPoint(current), preferred: .cherryPick)
            }
        }
        if let destination = current ?? snapshot.references.first(where: { $0.kind == .local }) {
            AppMenuItem("Revert Tip Commit on “" + destination.name + "”…", systemImage: RevisionOperation.revert.icon,
                        isEnabled: canMoveBranches) {
                showActions(RevisionPoint(reference), target: RevisionPoint(destination), preferred: .revert)
            }
            AppMenuItem("Reset “" + destination.name + "” to This Tip…", systemImage: RevisionOperation.reset.icon,
                        isEnabled: canMoveBranches) {
                showActions(RevisionPoint(reference), target: RevisionPoint(destination), preferred: .reset)
            }
        }
        AppMenuItem.divider
        if reference.kind != .tag, let current, current.id != reference.id {
            AppMenuItem("Rebase \(current.name) onto This Branch…", systemImage: "arrow.turn.up.right",
                        isEnabled: canMoveBranches) {
                showActions(RevisionPoint(current), target: RevisionPoint(reference), preferred: .rebase)
            }
        }

        AppMenuItem("Create Tag Here…", systemImage: "tag", isEnabled: canMoveBranches) {
            tagTarget = RevisionPoint(reference)
        }
        if reference.kind == .tag && !snapshot.remotes.isEmpty {
            AppMenuItem.submenu("Push Tag to…", systemImage: "arrow.up.to.line", isEnabled: canMoveBranches) {
                for remote in snapshot.remotes {
                    AppMenuItem(remote, systemImage: "network") { performBranchAction(.pushTag(reference, remote: remote)) }
                }
            }
        }
        AppMenuItem("Create Branch from Here…", systemImage: "plus", isEnabled: canMoveBranches) {
            nameBranch(.create(reference))
        }
        AppMenuItem.divider
        AppMenuItem(reference.kind == .tag ? "Jump to Tagged Commit" : "Jump to Branch Tip", systemImage: "scope") {
            tab.selection = .reference(reference.id)
            tab.diff = nil
            tab.commitJump = CommitJump(commitID: reference.commitID)
        }
        AppMenuItem("Copy Commit Hash", systemImage: "number") {
            copyGitText(reference.commitID)
        }
        AppMenuItem.divider
        if reference.kind == .tag {
            AppMenuItem("Delete Local Tag…", systemImage: "trash", role: .destructive,
                        isEnabled: canMoveBranches && reference.tagObjectID != nil) { tagToDelete = reference }
            if !snapshot.remotes.isEmpty {
                AppMenuItem("Delete Remote Tag…", systemImage: "trash", role: .destructive, isEnabled: canMoveBranches) {
                    remoteTagReview = RemoteTagReview(root: tab.root, remotes: snapshot.remotes, preferredTag: reference.name)
                }
            }
        } else {
            deletionMenu(reference)
        }
    }

    private func deletionChoices(_ ref: RepositoryReference) -> [BranchDeletion] {
        canMoveBranches ? BranchDeletion.choices(for: ref, in: snapshot) : []
    }

    private func deletionMenu(_ ref: RepositoryReference) -> AppMenuItem {
        let choices = deletionChoices(ref)
        return AppMenuItem.submenu("Delete…", systemImage: "trash", isEnabled: !choices.isEmpty) {
            for choice in choices {
                AppMenuItem(choice.title + "…", systemImage: "trash", role: .destructive) { deleting = choice }
            }
        }
    }
}

private struct IntegrationBar: View {
    @Environment(\.repositoryActivity) private var activity
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let integration: GitIntegration
    let operation: String?
    let hasConflicts: Bool
    let isBusy: Bool
    let perform: (GitBranchAction) -> Void
    @State private var confirmingAbort = false
    @State private var confirmingSkip = false

    var body: some View {
        HStack(spacing: zoom(12)) {
            VStack(alignment: .leading, spacing: zoom(3)) {
                Label(operation ?? "\(integration.title) in progress", systemImage: "arrow.triangle.merge")
                    .font(zoom.font(.callout).weight(.semibold))
                if hasConflicts {
                    Text("Select a conflicted file in WIP to resolve it.")
                        .font(zoom.font(.caption))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(zoomed: "Continue \(integration.title)", progress: activity == .continueIntegration ? "Continuing…" : nil) {
                perform(.continueIntegration(integration))
            }
            .disabled(hasConflicts || isBusy)
            if integration != .merge {
                Button(zoomed: "Skip commit…", progress: activity == .skipIntegration ? "Skipping…" : nil) { confirmingSkip = true }
                    .disabled(isBusy)

            }
            Button(zoomed: "Abort…", progress: activity == .abortIntegration ? "Aborting…" : nil) { confirmingAbort = true }
                .disabled(isBusy)
        }
        .padding(.horizontal, zoom(12))
        .padding(.vertical, zoom(8))
        .background(theme.workspace.panel)
        .workspaceConfirmation(isPresented: $confirmingSkip,
            decision: WorkspaceDecision(title: "Skip this commit and its changes?", icon: "forward.end",
                actions: [.init(title: "Skip commit", destructive: true) { perform(.skipIntegration(integration)) }]))
        .workspaceConfirmation(isPresented: $confirmingAbort,
            decision: WorkspaceDecision(title: "Abort \(integration.title)?",
                message: "Git will discard conflict resolutions from this \(integration.rawValue).",
                actions: [.init(title: "Abort \(integration.title)", destructive: true) { perform(.abortIntegration(integration)) }]))
    }
}

private enum BranchDraft {
    case create(RepositoryReference)
    case track(RepositoryReference)

    var title: String {
        switch self {
        case .create: "Create Branch"
        case .track: "Create Tracking Branch"
        }
    }

    var message: String {
        switch self {
        case .create(let reference): "Starts at \(reference.name)."
        case .track(let reference): "Tracks \(reference.name)."
        }
    }

    var suggestedName: String {
        switch self {
        case .create: ""
        case .track(let reference):
            reference.remoteTarget?.name ?? String(reference.name.split(separator: "/", maxSplits: 1).last ?? "")
        }
    }

    func action(named name: String) -> GitBranchAction {
        switch self {
        case .create(let reference): .createAndSwitch(name: name, start: reference)
        case .track(let reference): .track(name: name, remote: reference)
        }
    }
}

private struct HistoryView<Center: View, Worktree: View>: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private struct LoadRequest: Equatable {
        let snapshot: UUID
        let maximum: Int
        let pinnedTips: [String]
        let retry: Int
    }

    let snapshot: RepositorySnapshot
    let resetSidebarWidth: () -> Void
    let pins: [RepositoryReference]
    let togglePin: (RepositoryReference) -> Void
    let selectedReference: RepositoryReference?
    let pendingCommitBatch: CommitBatch?
    let resumeBatchReview: () -> Void
    @Binding var selection: HistorySelection?
    @Binding var maximum: Int
    @Binding var jump: CommitJump?
    let worktreeFileCommit: String?
    let onSelectReference: (RepositoryReference) -> Void
    let onCheckout: (RepositoryReference) -> Void
    let onTrack: (RepositoryReference) -> Void
    let onPush: (RepositoryReference) -> Void
    let onDrop: (BranchDrag, RevisionPoint) -> Bool
    let openBatch: (CommitBatch) -> Void
    let openActions: (RevisionPoint, RevisionOperation?) -> Void
    let createTag: (RevisionPoint) -> Void
    let canAct: Bool
    let referenceMenu: (RepositoryReference) -> [AppMenuItem]
    let deletionChoices: (RepositoryReference) -> [BranchDeletion]
    let requestDelete: (BranchDeletion) -> Void
    let selectStash: (GitStash) -> Void
    let stashMenuItems: (GitStash) -> [StashMenuItem]
    let revealStashBase: (GitStash) -> Void
    let revealingStash: String?
    let showsDiff: Bool
    let activeDiffPath: String?
    let backToHistory: () -> Void
    @ViewBuilder let center: () -> Center
    @ViewBuilder let worktree: () -> Worktree
    let viewDiff: (DiffRequest.Source, CommitFile) -> Void

    @AppStorage("historyInspectorWidth") private var savedInspectorWidth: Double = 0
    @AppStorage("historyBranchTagWidth") private var branchTagWidth: Double = 0
    @AppStorage("historyGraphWidth") private var graphWidth: Double = 0
    @AppStorage("historyCommitMessageWidth") private var messageWidth: Double = 0
    @AppStorage("historyAuthorWidth") private var authorWidth: Double = 0
    @AppStorage("historyCommitDateWidth") private var dateWidth: Double = 0
    @State private var resizingColumn: (column: HistoryColumn, width: CGFloat)?
    @State private var graphOffset: CGFloat = 0
    @State private var historyOffset: CGFloat = 0
    @State private var dragWidth: Double?
    @State private var graph: CommitGraph?
    @State private var loadedMaximum = 0
    @State private var loadedSnapshot: UUID?
    @State private var loadedCommits: [GitCommit] = []
    @State private var unpublishedCommits: Set<String> = []
    @State private var scrollRequest: CommitJump?
    @State private var error: String?
    @State private var retry = 0

    var body: some View {
        Group {
            if let graph, graph.hasWorkingTree || !graph.rows.isEmpty || !snapshot.stashes.isEmpty {
                GeometryReader { geometry in
                    let availableWidth = geometry.size.width / zoom.scale
                    let maximumWidth = max(190, availableWidth - 188)
                    let automaticWidth = min(312, max(242, availableWidth * 0.25))
                    let preferred = savedInspectorWidth > 0 ? savedInspectorWidth : automaticWidth
                    let width = min(max(190, dragWidth ?? preferred), maximumWidth)
                    HStack(spacing: 0) {
                        Group {
                            if showsDiff && pendingCommitBatch == nil {
                                center().transition(.opacity)
                            } else {
                                commitList(graph).transition(.opacity)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .animation(WorkspaceMotion.panel(reduceMotion: reduceMotion), value: showsDiff)
                        WidthDivider(label: "Inspector width", width: width, limits: 190...maximumWidth, growsLeft: true, resize: { proposed, finished in
                            if finished {
                                savedInspectorWidth = proposed
                                dragWidth = nil
                            } else {
                                dragWidth = proposed
                            }
                        })
                        .frame(width: zoom(8))
                        ZStack { inspector(graph) }
                            .frame(width: zoom(width))
                            .frame(maxHeight: .infinity)
                            .background(theme.workspace.sidebar)
                            .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: selection)
                    }
                }
            } else if let error {
                GitErrorDetails(title: "Couldn’t load commit history", message: error)
                    .frame(maxWidth: zoom(560)).padding()
            } else if graph != nil {
                ContentUnavailableView("No Commits Yet", systemImage: "clock.arrow.circlepath",
                                       description: Text("Your first file changes will appear here as WIP."))
            } else {
                ProgressView("Reading commit history…")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let draft = pendingCommitBatch { batchSelectionBar(draft) }
        }
        .task(id: LoadRequest(snapshot: snapshot.id, maximum: maximum, pinnedTips: pins.map(\.commitID), retry: retry)) {
            await loadHistory(maximum: maximum, pinnedTips: pins.map(\.commitID))
        }
        .onChange(of: jump) {
            focusBranchTip()
        }
        .onChange(of: showsDiff) { _, visible in
            guard !visible, jump == nil, case .commit(let id) = selection else { return }
            scrollRequest = CommitJump(commitID: id, preservesSelection: true)
        }
    }

    private func batchSelectionBar(_ draft: CommitBatch) -> some View {
        let ids: [String]
        switch selection {
        case .commit(let id): ids = [id]
        case .commits(let selected): ids = selected
        default: ids = []
        }
        let selected = graph.map { graph in ids.compactMap { id in graph.indexByID[id].map { graph.rows[$0].commit } } } ?? []
        let additions = draft.newCommits(in: selected)
        return HStack(spacing: zoom(10)) {
            VStack(alignment: .leading, spacing: zoom(2)) {
                Label("Select commits to append", systemImage: "plus").font(zoom.font(.callout).weight(.semibold))
                Text(draft.countLabel + " queued · " + draft.target.name).font(zoom.font(.caption)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button("Back to review", action: resumeBatchReview)
            Button(additions.isEmpty ? "Add selected" : "Add " + String(additions.count) + (additions.count == 1 ? " commit" : " commits")) {
                draft.append(selected)
                resumeBatchReview()
            }
            .buttonStyle(.borderedProminent).disabled(additions.isEmpty)
        }
        .padding(.horizontal, zoom(12)).padding(.vertical, zoom(7)).background(theme.workspace.panel)
    }

    private func loadHistory(maximum: Int, pinnedTips: [String]) async {
        do {
            let root = snapshot.repository.root
            let dirty = !snapshot.repository.changes.isEmpty
            let head = snapshot.repository.headID
            let tipColors = snapshot.colors.byTip
            let stashes = snapshot.stashes
            let commits: [GitCommit]
            let unpublished: Set<String>
            if loadedSnapshot == snapshot.id && loadedMaximum == maximum {
                commits = loadedCommits
                unpublished = unpublishedCommits
            } else {
                let publicationHead = snapshot.references.contains { $0.kind == .remote } ? head : nil
                async let pendingPublication = GitHistory.unpublishedCommits(in: root, head: publicationHead, maximum: maximum)
                commits = try await GitHistory.commits(in: root, maximum: maximum)
                unpublished = await pendingPublication
            }
            try Task.checkCancellation()
            let loaded = await Task.detached(priority: .userInitiated) {
                CommitGraph(
                    commits: commits,
                    hasWorkingTree: dirty,
                    head: head,
                    tipColors: tipColors,
                    pinnedTips: pinnedTips,
                    stashes: stashes
                )
            }.value
            guard !Task.isCancelled else { return }
            let restoresSelection = graph == nil && jump == nil
            graph = loaded
            loadedCommits = commits
            unpublishedCommits = unpublished
            loadedMaximum = maximum
            loadedSnapshot = snapshot.id
            error = nil
            switch selection {
            case .stash(let id) where snapshot.stashes.contains(where: { $0.id == id }): break
            case .workInProgress where dirty: break
            case .commit(let id) where loaded.indexByID[id] != nil:
                if restoresSelection { scrollRequest = CommitJump(commitID: id, preservesSelection: true) }
            case .commits(let ids):
                selection = HistorySelection.selectedCommits(loaded.parentFirst(ids))
            default: selection = dirty ? .workInProgress : loaded.rows.first.map { .commit($0.id) }
            }
            focusBranchTip()
        } catch {
            guard !Task.isCancelled else { return }
            if loadedSnapshot != snapshot.id || loadedMaximum >= maximum { graph = nil }
            self.error = error.localizedDescription
        }
    }

    private func loadOlderCommits() {
        guard jump == nil, loadedSnapshot == snapshot.id, loadedMaximum == maximum,
              graph?.rows.count == maximum else { return }
        maximum += GitHistory.pageSize
    }

    private func focusBranchTip() {
        guard let jump, let graph, loadedSnapshot == snapshot.id, loadedMaximum == maximum else { return }
        if graph.indexByID[jump.commitID] != nil {
            if !jump.preservesSelection { selection = .commit(jump.commitID) }
            scrollRequest = jump
            self.jump = nil
        } else if graph.rows.count == maximum {
            maximum += jump.preservesSelection ? maximum : GitHistory.pageSize
        } else {
            self.jump = nil
        }
    }

    private func commitList(_ graph: CommitGraph) -> some View {
        GeometryReader { geo in
            let viewportWidth = geo.size.width
            let columns = HistoryColumns(width: viewportWidth, lanes: graph.laneCount,
                                         preferred: preferredHistoryWidths, zoom: zoom)
            VStack(spacing: 0) {
                if snapshot.references.contains(where: { $0.kind != .tag }) {
                    PinnedBranchesBar(snapshot: snapshot, pins: pins, selectedID: selectedReference?.id,
                                      compact: viewportWidth < zoom(315),
                                      select: onSelectReference, toggle: togglePin)
                }
                alignedHistoryColumns(HistoryColumnHeader(columns: columns, resize: resizeHistoryColumn),
                                      columns: columns, viewportWidth: viewportWidth)
                    .appContextMenu {
                        AppMenuItem("Reset History Layout", systemImage: "arrow.counterclockwise") {
                            resetSidebarWidth()
                            savedInspectorWidth = 0
                            for column in HistoryColumn.allCases {
                                resizeHistoryColumn(column, width: 0, finished: true)
                            }
                            graphOffset = 0
                        }
                    }
                historyTable(graph, columns: columns, viewportWidth: viewportWidth)
                if columns.graphScrollLimit > 0 {
                    alignedHistoryColumns(HistoryGraphFooter(columns: columns, graphOffset: scaledGraphOffset),
                                          columns: columns, viewportWidth: viewportWidth)
                }
                if loadedMaximum < maximum {
                    if let error {
                        HStack {
                            Text("Couldn’t load older commits").help(error)
                            Button("Retry") {
                                self.error = nil
                                retry += 1
                            }
                        }
                        .padding(zoom(6))
                    } else {
                        ProgressView("Loading older commits…")
                            .controlSize(.small)
                            .padding(zoom(6))
                    }
                }
            }
            .onChange(of: columns.graphScrollLimit) {
                scaledGraphOffset.wrappedValue = columns.clampGraphOffset(scaledGraphOffset.wrappedValue)
            }
        }
        .onDisappear { historyOffset = 0 }
        .background(theme.workspace.history)
    }

    private func alignedHistoryColumns(_ view: some View, columns: HistoryColumns, viewportWidth: CGFloat) -> some View {
        view
            .frame(width: max(viewportWidth, columns.totalWidth))
            .offset(x: -historyOffset)
            .frame(width: viewportWidth, alignment: .leading)
            .contentShape(Rectangle())
            .clipped()
    }

    private func historyTable(_ graph: CommitGraph, columns: HistoryColumns, viewportWidth: CGFloat) -> some View {
        CommitTable(graph: graph, columns: columns, viewportWidth: viewportWidth, graphOffset: scaledGraphOffset,
                    historyScrolled: { historyOffset = $0 }, loadOlderCommits: loadOlderCommits,
                    snapshot: snapshot, unpublishedCommits: unpublishedCommits,
                    selection: $selection, jump: scrollRequest,
                    focusedReferenceID: selectedReference?.id,
                    deletionChoices: deletionChoices, requestDelete: requestDelete, checkout: onCheckout,
                    pinnedIDs: Set(pins.map(\.id)), togglePin: togglePin,
                    openActions: openActions, openBatch: openBatch, createTag: createTag,
                    selectStash: selectStash, stashMenuItems: stashMenuItems, canAct: canAct,
                    onDrop: onDrop, expandedBadges: expandedBadges) { references, promotion in
            BranchBadges(groups: references, snapshot: snapshot, promotion: promotion, badge: referenceBadge, actions: referenceMenu)
        }
    }

    private var scaledGraphOffset: Binding<CGFloat> {
        Binding(get: { zoom(graphOffset) }, set: { graphOffset = $0 / zoom.scale })
    }

    private var preferredHistoryWidths: [HistoryColumn: CGFloat] {
        var widths: [HistoryColumn: CGFloat] = [
            .refs: branchTagWidth, .graph: graphWidth, .message: messageWidth, .author: authorWidth, .date: dateWidth
        ]
        if let resizingColumn { widths[resizingColumn.column] = resizingColumn.width }
        return widths
    }

    private func resizeHistoryColumn(_ column: HistoryColumn, width: CGFloat, finished: Bool) {
        guard finished else {
            resizingColumn = (column, width)
            return
        }
        switch column {
        case .refs: branchTagWidth = width
        case .graph: graphWidth = width
        case .message: messageWidth = width
        case .author: authorWidth = width
        case .date: dateWidth = width
        }
        resizingColumn = nil
    }

    private func locationLabel(_ badge: GraphReferenceBadge) -> some View {
        BranchLocationLabel(badge: badge, repository: snapshot.repository.root,
                            checkedOut: !badge.isUpstreamGhost && snapshot.isCheckedOut(badge.reference),
                            select: onSelectReference, checkout: onCheckout, drop: onDrop, menu: referenceMenu)
    }

    private func expandedBadges(_ badges: [GraphReferenceBadge]) -> AnyView {
        AnyView(LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(badges) { badge in
                let ref = badge.reference
                let current = snapshot.isCheckedOut(ref)
                let tint = current ? theme.workspace.accent : snapshot.colors.color(for: ref, using: theme)
                HStack(spacing: zoom(5)) {
                    locationLabel(badge)
                    Spacer(minLength: 0)
                    if !badge.isUpstreamGhost && ref.kind == .local && !current {
                        Button("Switch") { onCheckout(ref) }
                            .controlSize(.mini).fixedSize().disabled(!canAct)
                            .accessibilityLabel(snapshot.checkoutTitle(for: ref)).help(snapshot.checkoutTitle(for: ref))
                    }
                }
                .font(.system(size: zoom(GraphReferencePreview.fontSize), weight: current ? .semibold : .medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, zoom(7))
                .frame(maxWidth: .infinity, alignment: .leading).frame(height: zoom(GraphReferencePreview.rowHeight))
                .background {
                    GraphReferenceRowBackground(badge: badge, tint: tint.opacity(current ? 0.16 : 0.035))
                        .modifier(BranchDragControl(reference: ref, repository: snapshot.repository.root,
                                                    onSelect: onSelectReference, onCheckout: onCheckout, onDrop: onDrop))
                        .appContextMenu { referenceMenu(ref) }
                        .accessibilityHidden(true)
                }
            }
        })
    }

    private func referenceBadge(_ badge: GraphReferenceBadge) -> some View {
        let current = !badge.isUpstreamGhost && snapshot.isCheckedOut(badge.reference)
        let focusedGhost = badge.isUpstreamGhost && selectedReference?.id == badge.reference.id
        let color = snapshot.colors.graphColor(for: badge.ghostOf ?? badge.reference, using: theme)
        let shape = RoundedRectangle(cornerRadius: zoom(5))
        let background = current ? theme.workspace.commitButton : theme.workspace.primary.opacity(0.075)
        return locationLabel(badge)
            .font(.system(size: zoom(11), weight: current ? .medium : .regular, design: .monospaced))
            .foregroundStyle(current ? theme.workspace.commitButtonLabel : theme.workspace.primary.opacity(0.76))
            .padding(.horizontal, zoom(5))
            .padding(.vertical, zoom(2))
            .background(badge.isUpstreamGhost ? color.opacity(focusedGhost ? 0.15 : 0.04) : background, in: shape)
            .overlay {
                if badge.isUpstreamGhost {
                    shape.strokeBorder(color.opacity(focusedGhost ? 0.80 : 0.48),
                                       style: StrokeStyle(lineWidth: zoom(1), dash: [zoom(2), zoom(2)]))
                        .allowsHitTesting(false)
                } else if current {
                    shape.strokeBorder(theme.workspace.accent.opacity(0.24)).allowsHitTesting(false)
                }
            }
    }

    @ViewBuilder
    private func inspector(_ graph: CommitGraph) -> some View {
        if case .stash(let id) = selection, let stash = snapshot.stashes.first(where: { $0.id == id }) {
            StashInspector(stash: stash, root: snapshot.repository.root,
                           revealingBase: revealingStash == id || jump?.preservesSelection == true,
                           revealBase: { revealStashBase(stash) }, open: viewDiff).id(stash.id)
        } else if selection == .workInProgress, graph.hasWorkingTree {
            worktree()
        } else if case .commits(let ids) = selection {
            let commits = ids.compactMap { id in graph.indexByID[id].map { graph.rows[$0].commit } }
            VStack(alignment: .leading, spacing: zoom(10)) {
                Text("\(commits.count) commits selected").font(zoom.font(.headline))
                if pendingCommitBatch == nil {
                    Text("Right-click the selection to cherry-pick or revert these commits.").font(zoom.font(.callout)).foregroundStyle(.secondary)
                }
                OrderedCommitList(commits: commits)
            }.padding(zoom(12)).frame(maxHeight: .infinity, alignment: .top)
        } else if case .commit(let id) = selection, let index = graph.indexByID[id] {
            let commit = graph.rows[index].commit
            let refs = snapshot.references.filter { $0.commitID == id }
            CommitInspector(root: snapshot.repository.root, commit: commit, references: snapshot.references,
                            showAll: worktreeFileCommit == id, unpublished: unpublishedCommits.contains(id),
                            activeDiffPath: activeDiffPath,
                            onRevealParent: { parent in
                                if showsDiff { backToHistory() }
                                jump = CommitJump(commitID: parent)
                            }, branchInfo: {
                if let ref = refs.first(where: { $0.id == selectedReference?.id }) ?? refs.first(where: snapshot.isCheckedOut) ?? refs.first {
                    GraphBranchInspector(reference: ref, atCommit: refs, snapshot: snapshot, canAct: canAct,
                                         select: onSelectReference, checkout: onCheckout, track: onTrack, push: onPush, merge: { openActions(RevisionPoint($0), .merge) })
                }
            }) { file in
                viewDiff(file.unchanged ? .unchanged(commit) : .commit(commit), file)
            }
            .id(commit.id + (worktreeFileCommit == id ? "-all" : ""))
        } else {
            ContentUnavailableView("Select a Commit", systemImage: "sidebar.right")
        }
    }
}

private struct CommitInspector<BranchInfo: View>: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let root: URL
    let commit: GitCommit
    let references: [RepositoryReference]
    let unpublished: Bool
    let activeDiffPath: String?
    let onRevealParent: (String) -> Void
    @ViewBuilder let branchInfo: () -> BranchInfo
    let viewDiff: (CommitFile) -> Void

    @AppStorage(PreferenceKey.historyTree) private var tree = false
    @AppStorage(PreferenceKey.historyDescending) private var descending = false
    @State private var all = false
    @State private var files: [CommitFile] = []
    @State private var displayed: FileHierarchy<CommitFile>?
    @State private var expanded: Set<String> = []
    @State private var error: String?
    @State private var section: Section = .commit
    @State private var parentsExpanded = false
    @State private var lineCounts: GitHistory.LineCounts?
    @State private var preview: DiffRequest?
    @Namespace private var selectedSection

    private enum Section: Hashable { case commit, files }

    init(root: URL, commit: GitCommit, references: [RepositoryReference], showAll: Bool, unpublished: Bool = false,
         activeDiffPath: String? = nil, onRevealParent: @escaping (String) -> Void = { _ in },
         @ViewBuilder branchInfo: @escaping () -> BranchInfo, viewDiff: @escaping (CommitFile) -> Void) {
        self.root = root
        self.commit = commit
        self.references = references
        self.unpublished = unpublished
        self.activeDiffPath = activeDiffPath
        self.onRevealParent = onRevealParent
        self.branchInfo = branchInfo
        self.viewDiff = viewDiff
        _all = State(initialValue: showAll)
        _section = State(initialValue: activeDiffPath == nil ? .commit : .files)
    }

    var body: some View {
        VStack(spacing: 0) {
            if activeDiffPath != nil { sectionPicker }
            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: zoom(6)) {
                    if section == .commit || activeDiffPath == nil {
                        VStack(alignment: .leading, spacing: zoom(10)) {
                            overview
                            branchInfo()
                            parents
                        }
                        .padding(.vertical, zoom(10))
                    }
                    if section == .files || activeDiffPath == nil {
                        filesHeading
                        changedFiles
                    } else {
                        Button { section = .files } label: {
                            Label("View changed files", systemImage: "doc.on.doc")
                                .font(zoom.font(.callout))
                        }
                        .buttonStyle(.link)
                    }
                }
                .padding(.horizontal, zoom(14))
                .padding(.vertical, zoom(6))
                .transition(.opacity)
            }
        }
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: section)
        .onChange(of: activeDiffPath, initial: true) { old, path in
            guard let path else { return }
            if old == nil { section = .files }
            let components = path.split(separator: "/")
            for depth in 1..<max(1, components.count) {
                expanded.insert(components.prefix(depth).joined(separator: "/"))
            }
        }
        .workspaceSheet(item: $preview) { request in
            DiffView(selection: DiffSelection(request: request, sources: [request.source]),
                     snapshotID: request.id, chooseSource: { _ in }, close: { preview = nil }, quickLook: true)
                .frame(width: 768, height: 490)
        }
        .task(id: commit.id) {
            // Avoid computing diffs for every row passed during keyboard navigation.
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            let totals = try? await GitHistory.lineCounts(in: root, for: commit)
            if !Task.isCancelled { lineCounts = totals }
        }
        .task(id: all) {
            do {
                let changed = try await GitHistory.files(in: root, for: commit)
                let entries = all ? try await GitHistory.allFiles(in: root, for: commit, changes: changed) : changed
                let layout = FileHierarchy(entries, path: \.path)
                try Task.checkCancellation()
                files = changed
                displayed = layout
                error = nil
            } catch {
                if !Task.isCancelled { displayed = nil; self.error = error.localizedDescription }
            }
        }
    }

    private var sectionPicker: some View {
        HStack(spacing: zoom(2)) {
            sectionButton("Commit", section: .commit)
            sectionButton("Files", section: .files, count: files.count)
        }
        .padding(zoom(2))
        .background {
            RoundedRectangle(cornerRadius: zoom(7))
                .fill(theme.workspace.history)
                .strokeBorder(theme.workspace.divider)
        }
        .padding(zoom(10))
        .overlay(alignment: .bottom) { theme.workspace.divider.frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector")
    }

    private func sectionButton(_ title: String, section destination: Section, count: Int? = nil) -> some View {
        let selected = section == destination
        return Button { section = destination } label: {
            HStack(spacing: zoom(5)) {
                Text(title)
                if let count, count > 0 {
                    Text(count.formatted())
                        .font(zoom.font(.caption2).monospacedDigit())
                        .padding(.horizontal, zoom(5))
                        .background(Color.primary.opacity(0.075), in: Capsule())
                }
            }
            .font(zoom.font(.caption).weight(selected ? .semibold : .medium))
            .foregroundStyle(selected ? .primary : .secondary)
            .frame(maxWidth: .infinity)
            .frame(height: zoom(23))
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: zoom(5))
                        .fill(Color.primary.opacity(0.12))
                        .matchedGeometryEffect(id: "section-selection", in: selectedSection)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(count.map { "\($0) changed files" } ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func caption(_ title: String) -> some View {
        Text(verbatim: title.uppercased())
            .font(.system(size: zoom(10.5), weight: .medium))
            .tracking(zoom(0.7))
            .foregroundStyle(Color.primary.opacity(0.52))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: title))
    }

    private var filesHeading: some View {
        VStack(alignment: .leading, spacing: zoom(8)) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: zoom(6)) {
                    filesTitle
                    Spacer(minLength: 0)
                    fileListOptions
                }
                VStack(alignment: .leading, spacing: zoom(6)) {
                    filesTitle
                    fileListOptions
                }
            }
            layoutControls
        }
        .padding(.vertical, zoom(10))
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { theme.workspace.divider.frame(height: 1).padding(.horizontal, -zoom(14)) }
        .overlay(alignment: .bottom) { theme.workspace.divider.frame(height: 1).padding(.horizontal, -zoom(14)) }
    }

    private var filesTitle: some View {
        HStack(spacing: zoom(6)) {
            caption(all ? "Files at this commit" : "Changed files").accessibilityAddTraits(.isHeader)
            if let lineCounts, !all, lineCounts.additions + lineCounts.deletions > 0 {
                if lineCounts.additions > 0 {
                    Text("+\(lineCounts.additions)").foregroundStyle(theme.patch.addition)
                        .accessibilityLabel(lineCounts.additions == 1 ? "1 addition" : "\(lineCounts.additions) additions")
                }
                if lineCounts.deletions > 0 {
                    Text("−\(lineCounts.deletions)").foregroundStyle(theme.patch.deletion)
                        .accessibilityLabel(lineCounts.deletions == 1 ? "1 deletion" : "\(lineCounts.deletions) deletions")
                }
            } else if let displayed {
                Text(displayed.files.count.formatted()).foregroundStyle(.secondary)
            }
        }
        .font(.system(size: zoom(10.5), design: .monospaced))
        .help("\(files.count) changed files")
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: zoom(8)) {
            HStack(spacing: zoom(7)) {
                caption(commitKind)
                Spacer(minLength: 0)
                copySHA
            }
            Text(commit.subject)
                .font(.system(size: zoom(14), weight: .semibold))
                .lineSpacing(zoom(2))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(commit.subject)
            if !commit.message.isEmpty {
                Text(commit.message)
                    .font(zoom.font(.callout))
                    .foregroundStyle(.secondary)
                    .lineSpacing(zoom(3))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.top, zoom(3))
            }
            metadata
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, zoom(4))
        .appContextMenu {
            AppMenuItem("Copy Commit SHA", systemImage: "number") { copyGitText(commit.id) }
            AppMenuItem("Copy Commit Summary", systemImage: "doc.on.doc") { copyGitText(commit.subject) }
            RepositoryReference.copyNameItems(for: references.filter { $0.commitID == commit.id })
        }
    }

    private var commitKind: String {
        if unpublished { return "Unpushed commit" }
        return commit.parents.count > 1 ? "Merge commit" : "Selected commit"
    }

    private var copySHA: some View {
        HStack(spacing: zoom(4)) {
            Text(commit.shortID)
                .monospaced()
                .accessibilityLabel("Commit " + commit.shortID)
                .accessibilityIdentifier("commit:  " + commit.shortID)
            Button { copyGitText(commit.id) } label: {
                Image(systemName: "document.on.document")
                    .foregroundStyle(.secondary)
                    .frame(width: zoom(17), height: zoom(19))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Copy full SHA")
            .help("Copy full SHA · " + commit.id)
        }
        .font(.system(size: zoom(11), design: .monospaced))
        .foregroundStyle(.secondary)
        .fixedSize()
    }

    private var metadata: some View {
        HStack(spacing: zoom(8)) {
            AuthorAvatar(name: commit.author, size: 20)
            Text(commit.author).help(commit.author)
            if let date = commit.date {
                metadataSeparator
                Text(date, format: .dateTime.month(.abbreviated).day().hour().minute())
                    .help(date.formatted(date: .complete, time: .shortened))
                    .layoutPriority(1)
            }
        }
        .font(.system(size: zoom(11.5)))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private var metadataSeparator: some View {
        Circle().fill(.tertiary).frame(width: zoom(2), height: zoom(2))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var parents: some View {
        if let first = commit.parents.first {
            VStack(spacing: zoom(3)) {
                parentRow(first, title: commit.parents.count == 1 ? "Parent" : "First parent")
                if commit.parents.count > 1 {
                    Button {
                        withAnimation(WorkspaceMotion.selection(reduceMotion: reduceMotion)) {
                            parentsExpanded.toggle()
                        }
                    } label: {
                        HStack {
                            caption("Merged in")
                            Spacer(minLength: 0)
                            Text("\(commit.parents.count - 1)")
                            Image(systemName: "chevron.down")
                                .rotationEffect(.degrees(parentsExpanded ? 180 : 0))
                        }
                        .foregroundStyle(.secondary)
                        .frame(minHeight: zoom(20))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(parentsExpanded ? "Expanded" : "Collapsed")
                    if parentsExpanded {
                        ForEach(Array(commit.parents.dropFirst().enumerated()), id: \.offset) { _, parent in
                            parentRow(parent, title: "Merged parent")
                        }
                    }
                }
            }
            .font(zoom.font(.caption))
        }
    }

    private func parentRow(_ parent: String, title: String) -> some View {
        let parentRefs = references.filter { $0.commitID == parent }
        let names = parentRefs.map(\.name).joined(separator: ", ")
        return Button { onRevealParent(parent) } label: {
            HStack(spacing: zoom(6)) {
                caption(title)
                Spacer(minLength: 0)
                Text(parent.prefix(7)).font(.system(size: zoom(11.5), design: .monospaced))
                    .foregroundStyle(Color.primary.opacity(0.7))
            }
            .frame(minHeight: zoom(20))
            .contentShape(Rectangle())
        }
        .buttonStyle(InspectorFileRowStyle())
        .accessibilityLabel(title + ", " + parent.prefix(7))
        .help("Reveal " + parent + " in history" + (names.isEmpty ? "" : " · " + names))
        .appContextMenu {
            AppMenuItem("Copy Commit SHA", systemImage: "number") { copyGitText(parent) }
            RepositoryReference.copyNameItems(for: parentRefs)
        }
    }

    @ViewBuilder
    private var changedFiles: some View {
        if let displayed {
            if files.isEmpty && !all {
                Text("No changed files").font(zoom.font(.caption)).foregroundStyle(theme.workspace.secondary)
            }
            if tree && !displayed.folders.isEmpty {
                let folders = Set(displayed.folders.keys)
                let allExpanded = folders.isSubset(of: expanded)
                Button(allExpanded ? "Collapse All" : "Expand All") { expanded = allExpanded ? [] : folders }
                    .buttonStyle(.plain).font(zoom.font(.caption))
            }
            ForEach(displayed.rows(tree: tree, descending: descending, expanded: expanded)) { row in
                fileRow(row)
            }
        } else if let error {
            GitErrorDetails(title: "Couldn’t read changed files", message: error)
        } else {
            ProgressView().controlSize(.small)
        }
    }

    @ViewBuilder
    private var fileListOptions: some View {
        if displayed != nil {
            HStack(spacing: zoom(6)) {
                Button { descending.toggle() } label: {
                    Image(systemName: descending ? "arrow.up" : "arrow.down")
                        .frame(width: zoom(20), height: zoom(22))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Reverse file order")
                .help("Reverse file order")
                Toggle("View all", isOn: $all)
                    .toggleStyle(.checkbox).controlSize(.small)
                    .accessibilityLabel("View all files")
            }
            .font(.system(size: zoom(11)))
            .foregroundStyle(theme.workspace.secondary)
        }
    }

    private var layoutControls: some View {
        HStack(spacing: 0) {
            layoutButton("Path", isTree: false)
            layoutButton("Tree", isTree: true)
        }
        .padding(zoom(2))
        .background(theme.workspace.input, in: RoundedRectangle(cornerRadius: zoom(7)))
        .overlay { RoundedRectangle(cornerRadius: zoom(7)).strokeBorder(theme.workspace.divider).allowsHitTesting(false) }
    }

    private func layoutButton(_ title: String, isTree: Bool) -> some View {
        let selected = tree == isTree
        return Button { tree = isTree } label: {
            Text(title)
                .font(.system(size: zoom(11), weight: .medium))
                .foregroundStyle(selected ? theme.workspace.primary : theme.workspace.secondary)
                .frame(maxWidth: .infinity, minHeight: zoom(24))
                .background(selected ? theme.workspace.segmentActive : .clear, in: RoundedRectangle(cornerRadius: zoom(5)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func fileRow(_ row: FileHierarchy<CommitFile>.Row) -> some View {
        HStack(spacing: 0) {
            fileButton(row)
            if let file = row.file {
                Button { quickLook(file) } label: {
                    Image(systemName: "eye")
                        .foregroundStyle(.secondary)
                        .frame(width: zoom(22), height: zoom(24))
                        .contentShape(Rectangle())
                }
                .buttonStyle(InspectorFileRowStyle())
                .font(zoom.font(.caption))
                .accessibilityLabel("Quick Look " + file.path)
                .help("Quick Look")
            }
        }
        .appContextMenu {
            if let file = row.file {
                AppMenuItem(file.unchanged ? "Open File" : "Open Diff",
                            systemImage: file.unchanged ? "doc" : "rectangle.split.2x1") { viewDiff(file) }
                AppMenuItem("Quick Look", systemImage: "eye") { quickLook(file) }
                AppMenuItem.divider
            }
            fileLocationMenu(root: root, path: row.path)
            AppMenuItem("Copy Commit SHA", systemImage: "number") { copyGitText(commit.id) }
        }
    }

    private func quickLook(_ file: CommitFile) {
        preview = DiffRequest(root: root, path: file.path, originalPath: file.originalPath,
                              source: file.unchanged ? .unchanged(commit) : .commit(commit))
    }

    private func fileIcon(_ name: String) -> some View {
        let icon: (String, Color) = switch (name as NSString).pathExtension.lowercased() {
        case "md", "txt", "rtf": ("doc.text", theme.pull.mint)
        case "json", "jsonc": ("curlybraces", theme.pull.amber)
        case "yml", "yaml", "swift", "ts", "tsx", "js", "jsx", "html", "css": ("chevron.left.forwardslash.chevron.right", theme.pull.blue)
        case "jpg", "jpeg", "png", "webp", "svg", "gif": ("photo", theme.pull.violet)
        default: ("doc", .secondary)
        }
        return Image(systemName: icon.0)
            .foregroundStyle(icon.1)
            .frame(width: zoom(14))
            .accessibilityHidden(true)
    }

    private func fileButton(_ row: FileHierarchy<CommitFile>.Row) -> some View {
        let selected = row.file?.path == activeDiffPath && activeDiffPath != nil
        let isExpanded = expanded.contains(row.path)
        let path = formatPath(row.path, original: row.file?.originalPath)
        let components = row.path.split(separator: "/")
        let name = String(components.last ?? "")
        let folder = components.dropLast().joined(separator: "/")
        return Button {
            if let file = row.file { viewDiff(file) }
            else {
                withAnimation(WorkspaceMotion.selection(reduceMotion: reduceMotion)) {
                    if !expanded.insert(row.path).inserted { expanded.remove(row.path) }
                }
            }
        } label: {
            HStack(spacing: zoom(7)) {
                if row.file == nil {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    Image(systemName: isExpanded ? "folder.fill" : "folder")
                } else {
                    fileIcon(name)
                }
                VStack(alignment: .leading, spacing: zoom(2)) {
                    Text(!tree && row.file?.originalPath != nil ? path : name)
                        .font(.system(size: zoom(11.5), weight: selected ? .semibold : .regular, design: .monospaced))
                        .lineLimit(1).truncationMode(.middle)
                    if !tree && !folder.isEmpty {
                        Text(folder + "/").font(.system(size: zoom(10), design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer(minLength: 0)
                let counts = Dictionary(grouping: row.files.filter { !$0.unchanged }, by: \.status)
                ForEach(counts.keys.sorted { $0.rawValue < $1.rawValue }, id: \.self) { status in
                    let color = statusColor(status, using: theme)
                    let count = counts[status]?.count ?? 0
                    Text(row.file == nil ? "\(count)" : String(status.rawValue.prefix(1)))
                        .font(.system(size: zoom(10), weight: .medium, design: .monospaced))
                        .foregroundStyle(color)
                        .padding(.horizontal, zoom(4))
                        .frame(minWidth: zoom(16), minHeight: zoom(16))
                        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: zoom(4)))
                        .accessibilityLabel(row.file == nil ? "\(count) " + status.rawValue : status.rawValue)
                        .help(status.rawValue)
                }
            }
            .padding(.horizontal, zoom(6))
            .padding(.leading, tree ? zoom(CGFloat(min(6, max(0, components.count - 1))) * 10) : 0)
            .frame(minHeight: zoom(tree ? 26 : 40))
            .contentShape(Rectangle())
        }
        .buttonStyle(InspectorFileRowStyle(selected: selected))
        .font(zoom.font(.caption))
        .help(row.path)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct WorkspaceRowSurface: ViewModifier {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false
    var selected = false
    var current = false

    private var fill: Color {
        if selected { return theme.workspace.selection }
        if current && hovered && isEnabled { return theme.workspace.primary.opacity(0.085) }
        if hovered && isEnabled { return theme.workspace.primary.opacity(0.055) }
        return .clear
    }

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: zoom(6)).fill(fill)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
            }
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
    }
}

private struct ToolbarOutline: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    var selected = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: zoom(8))
        return shape.fill(selected ? theme.workspace.selection : theme.workspace.card)
            .overlay {
                shape.strokeBorder(selected ? theme.workspace.focus : theme.workspace.divider)
            }
    }
}

struct WorkspaceActionsButton: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let showing: Bool
    var working = false
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: zoom(6)) {
                Text(title).font(.system(size: zoom(13), weight: .regular)).actionGlimmer(working)
                Image(systemName: working ? "hourglass" : "chevron.down")
                    .font(.system(size: zoom(10), weight: .medium))
                    .rotationEffect(.degrees(showing ? 180 : 0))
                    .foregroundStyle(showing ? .primary : .secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, zoom(13))
            .frame(height: zoom(31))
            .background { ToolbarOutline(selected: showing) }
            .contentShape(Rectangle())
        }
        .buttonStyle(WorkspaceToolbarButtonStyle())
        .fixedSize()
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: showing)
        .accessibilityLabel(title)
        .accessibilityValue(working ? "Working…" : showing ? "Expanded" : "Collapsed")
        .workspaceDropdownAnchor(.actions)
    }
}

private struct WorkspaceToolbarIcon: View {
    @Environment(\.appZoomLevel) private var zoom
    let name: String

    var body: some View {
        Image(systemName: name)
            .font(.system(size: zoom(14), weight: .regular))
            .foregroundStyle(.secondary)
            .frame(width: zoom(27), height: zoom(30))
            .contentShape(Rectangle())
    }
}

private struct PullNotificationBell: View {
    @Environment(PullMonitor.self) private var monitor
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let showing: Bool
    let toggle: () -> Void

    var body: some View {
        let count = monitor.unreadCount
        Button(action: toggle) {
            WorkspaceToolbarIcon(name: "bell")
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Circle().fill(theme.workspace.accent)
                            .frame(width: zoom(7), height: zoom(7))
                            .overlay { Circle().stroke(theme.workspace.titlebar, lineWidth: zoom(1.5)) }
                            .padding(.top, zoom(4)).padding(.trailing, zoom(3))
                            .allowsHitTesting(false)
                    }
                }
        }
        .buttonStyle(WorkspaceToolbarButtonStyle(working: showing))
        .workspaceDropdownAnchor(.notifications)
        .accessibilityLabel("Notifications")
        .accessibilityValue("\(count) unread")
        .help(count == 0 ? "Notifications" : "Notifications (\(count) unread)")
    }
}

private struct PullNotificationMenu: View {
    @Environment(PullMonitor.self) private var monitor
    @Environment(GitHubAccount.self) private var account
    @Environment(SettingsPresentation.self) private var settings
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @FocusState private var focused: Bool
    let dismiss: () -> Void

    var body: some View {
        let items = monitor.notifications
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Notifications").font(.system(size: zoom(13), weight: .semibold))
                Spacer()
                if !items.isEmpty {
                    Button("Mark all as read") { monitor.markAllRead() }
                        .font(.system(size: zoom(11.5), weight: .medium))
                        .foregroundStyle(monitor.unreadCount > 0 ? theme.workspace.accentText : theme.workspace.muted)
                        .padding(zoom(5)).disabled(monitor.unreadCount == 0)
                }
            }
            .padding(.horizontal, zoom(14)).frame(height: zoom(40))
            theme.workspace.divider.frame(height: 1)
            if !monitor.notifyAssignments && !monitor.notifyReviews {
                message("PR alerts are off", "Choose assignments or review requests in notification settings.")
            } else if account.client == nil {
                message("GitHub account", account.busy ? "Connecting to GitHub…" : "Connect GitHub to see pull request alerts.")
            } else {
                if let error = monitor.error {
                    Text(error).foregroundStyle(theme.pull.amber).padding(zoom(12))
                }
                if items.isEmpty {
                    if monitor.error == nil {
                        message("No notifications", "Assignments and review requests from open repositories appear here.")
                    }
                } else if items.count <= 3 {
                    VStack(spacing: zoom(2)) { ForEach(items) { row($0) } }
                        .padding(zoom(6))
                } else {
                    ScrollView {
                        LazyVStack(spacing: zoom(2)) { ForEach(items) { row($0) } }
                            .padding(zoom(6))
                    }
                    .frame(maxHeight: zoom(292))
                }
            }
            theme.workspace.divider.frame(height: 1)
            Button {
                dismiss()
                settings.open(.accounts)
            } label: {
                Label("Notification settings", systemImage: "gearshape")
                    .foregroundStyle(theme.workspace.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(zoom(8))
            }
            .padding(zoom(6))
        }
        .font(.system(size: zoom(12)))
        .foregroundStyle(theme.workspace.primary)
        .buttonStyle(WorkspaceToolbarButtonStyle())
        .focusable().focusEffectDisabled().focused($focused)
        .onAppear { focused = true }
        .onExitCommand(perform: dismiss)
    }

    private func message(_ title: String, _ detail: String) -> some View {
        VStack(spacing: zoom(5)) {
            Text(title).fontWeight(.medium)
            Text(detail).foregroundStyle(theme.workspace.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }.padding(zoom(20)).frame(maxWidth: .infinity)
    }

    private func row(_ item: PullMonitor.Alert) -> some View {
        Button {
            dismiss()
            monitor.open(item)
        } label: {
            HStack(alignment: .top, spacing: zoom(8)) {
                Circle().fill(item.isUnread ? theme.workspace.accent : Color.clear)
                    .frame(width: zoom(6), height: zoom(6)).padding(.top, zoom(4))
                VStack(alignment: .leading, spacing: zoom(4)) {
                    Text(item.reason).font(.system(size: zoom(11), weight: .medium))
                        .foregroundStyle(item.isUnread ? theme.workspace.accentText : theme.workspace.secondary)
                    Text(verbatim: item.title).fontWeight(.medium).lineLimit(2)
                    Text("\(item.repository) #\(item.number)")
                        .font(.system(size: zoom(10.5), design: .monospaced))
                        .foregroundStyle(theme.workspace.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            .padding(zoom(8)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("notification-" + item.id)
        .accessibilityLabel("\(item.reason) · \(item.repository) #\(item.number) · \(item.title)")
        .accessibilityValue(item.isUnread ? "Unread" : "Read")
    }
}

private struct WorkspaceToolbarButtonStyle: ButtonStyle {
    var working = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(WorkspaceRowSurface(selected: configuration.isPressed || working))
            .opacity(isEnabled || working ? 1 : 0.4)
    }
}

struct WidthDivider: NSViewRepresentable {
    @Environment(\.appTheme) private var theme
    @Environment(\.appZoom) private var zoom
    let label: String
    let width: CGFloat
    let limits: ClosedRange<CGFloat>
    var growsLeft = false
    var showsGripOnHoverOnly = false
    var collapse: (() -> Void)? = nil
    let resize: (CGFloat, Bool) -> Void

    func makeNSView(context: Context) -> Handle { Handle() }

    func updateNSView(_ handle: Handle, context: Context) {
        if handle.theme != theme || handle.showsGripOnHoverOnly != showsGripOnHoverOnly {
            handle.showsGripOnHoverOnly = showsGripOnHoverOnly
            handle.theme = theme
            handle.needsDisplay = true
        }
        handle.zoomScale = zoom.wrappedValue.scale
        handle.width = width
        handle.limits = limits
        handle.growsLeft = growsLeft
        handle.collapse = collapse
        handle.toolTip = label + (collapse == nil ? " · Drag to resize" : " · Drag past the minimum width to hide")
        handle.setAccessibilityLabel(label)
        handle.setAccessibilityValue(NSNumber(value: Double(width)))
        handle.resize = resize
    }

    final class Handle: NSView {
        var theme = AppTheme.defaultTheme
        var zoomScale: CGFloat = 1
        var width: CGFloat = 294
        var limits: ClosedRange<CGFloat> = 0...294
        var growsLeft = false
        var showsGripOnHoverOnly = false
        var resize: ((CGFloat, Bool) -> Void)?
        var collapse: (() -> Void)?
        private static let collapseDistance: CGFloat = 44
        private var startX: CGFloat = 0
        private var startWidth: CGFloat = 0
        private var trackingGrip: NSTrackingArea?
        private var hovered = false

        override init(frame: NSRect) {
            super.init(frame: frame)
            setAccessibilityElement(true)
            setAccessibilityRole(.splitter)
        }

        required init?(coder: NSCoder) { nil }

        override func draw(_ dirtyRect: NSRect) {
            if showsGripOnHoverOnly && !hovered { return }
            NSColor(theme.workspace.sidebar).setFill()
            bounds.fill()
            NSColor(theme.workspace.divider).setFill()
            NSRect(x: bounds.midX, y: 0, width: 1, height: bounds.height).fill()
            NSColor.secondaryLabelColor.withAlphaComponent(hovered ? 0.72 : 0.24).setFill()
            let grip = min(24, bounds.height * 0.5)
            NSBezierPath(roundedRect: NSRect(x: bounds.midX - 1, y: bounds.midY - grip / 2, width: 2, height: grip),
                         xRadius: 1.5, yRadius: 1.5).fill()
        }

        override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingGrip { removeTrackingArea(trackingGrip) }
            let tracking = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeInKeyWindow, .mouseEnteredAndExited],
                                           owner: self, userInfo: nil)
            addTrackingArea(tracking)
            trackingGrip = tracking
        }

        override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
        override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }

        override func mouseDown(with event: NSEvent) {
            startX = event.locationInWindow.x
            startWidth = width
        }

        override func mouseDragged(with event: NSEvent) { move(event, finished: false) }
        override func mouseUp(with event: NSEvent) { move(event, finished: true) }

        private func move(_ event: NSEvent, finished: Bool) {
            let delta = (event.locationInWindow.x - startX) / zoomScale
            let proposed = startWidth + (growsLeft ? -delta : delta)
            if finished, proposed <= limits.lowerBound - Self.collapseDistance, let collapse {
                collapse()
            } else {
                resize?(min(limits.upperBound, max(limits.lowerBound, proposed)), finished)
            }
        }

        override func accessibilityPerformIncrement() -> Bool { resize?(min(limits.upperBound, width + 32), true); return true }
        override func accessibilityPerformDecrement() -> Bool { resize?(max(limits.lowerBound, width - 32), true); return true }
    }
}

func statusColor(_ status: FileChange.Status, using theme: AppTheme) -> Color {
    switch status {
    case .added, .untracked: theme.patch.addition
    case .deleted, .conflict: theme.patch.deletion
    case .modified, .typeChanged: theme.pull.amber
    case .renamed, .copied, .changed: theme.workspace.accent
    }
}

private struct PaneHeader: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(3)) {
            Text(title)
                .font(zoom.font(.headline))
                .lineLimit(1)
            if let subtitle {
                Text(subtitle)
                    .font(zoom.font(.caption))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: zoom(32), alignment: .leading)
        .padding(.horizontal, zoom(14))
        .padding(.vertical, zoom(6))
        .background(theme.workspace.panel)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(theme.workspace.divider)
                .frame(height: 1)
                .accessibilityHidden(true)
        }
    }
}

func formatPath(_ path: String, original: String?) -> String {
    func escaped(_ name: String) -> String {
        name
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\t", with: "\\t")
    }
    let destination = escaped(path)
    return original.map { "\(escaped($0)) → \(destination)" } ?? destination
}
private struct CommitSearch: View {
    @Environment(\.appZoomLevel) private var zoom
    private let resultRowHeight: CGFloat = 26
    let root: URL
    let select: (GitCommit) -> Void
    @State private var query = ""
    @State private var results: [GitCommit] = []
    @State private var status = ""
    @State private var searchError: String?
    var body: some View {
        VStack(alignment: .leading, spacing: zoom(8)) {
            TextField("Search commit messages on all branches", text: $query)
                .textFieldStyle(.roundedBorder)
            if let searchError { GitErrorDetails(title: "Search failed", message: searchError) }
            if !status.isEmpty { Text(status).foregroundStyle(.secondary) }
            if !results.isEmpty {
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(results) { commit in
                            Button { select(commit) } label: {
                                HStack {
                                    Text(commit.shortID).font(zoom.font(.caption).monospaced()).foregroundStyle(.secondary)
                                    Text(commit.subject).lineLimit(1)
                                    Spacer()
                                }.frame(height: zoom(resultRowHeight)).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(commit.subject)
                            .accessibilityValue(commit.shortID)
                            .help(commit.subject)
                        }
                    }
                }.frame(height: zoom(min(250, CGFloat(results.count) * resultRowHeight)))
            }
        }.padding(zoom(12)).frame(width: zoom(360))
        .task(id: query) {
            searchError = nil
            results = []
            status = ""
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !term.isEmpty else { return }
            do {
                try await Task.sleep(for: .milliseconds(160))
                let found = try await GitHistory.commits(in: root, maximum: 30, query: term)
                try Task.checkCancellation()
                results = found
                if found.isEmpty { status = "No matching commits" }
            } catch { if !Task.isCancelled { searchError = error.localizedDescription } }
        }
    }
}

private struct BranchBadges<Badge: View>: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let groups: [GraphReferenceBadge]
    let snapshot: RepositorySnapshot
    let promotion: GraphReferencePromotion
    @ViewBuilder let badge: (GraphReferenceBadge) -> Badge
    let actions: (RepositoryReference) -> [AppMenuItem]
    var body: some View {
        GeometryReader { geo in
            let layout = GraphReferenceLayout(groups, available: geo.size.width / zoom.scale,
                                              preferredID: promotion.badgeID, isCheckedOut: snapshot.isCheckedOut)
            HStack(spacing: zoom(4)) {
                ForEach(layout.visible) { group in badge(group) }
                if !layout.hidden.isEmpty { overflow(layout.hidden) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .clipped()
        }
    }

    private func overflow(_ hidden: ArraySlice<GraphReferenceBadge>) -> some View {
        AppMenu {
            for group in hidden {
                AppMenuItem.submenu(group.upstreamStatus ?? group.name) {
                    AppMenuItem("Show Label in Graph", systemImage: "scope") { promotion.badgeID = group.id }
                    AppMenuItem.divider
                    if group.references.count == 1 {
                        actions(group.reference)
                    } else {
                        for ref in group.references {
                            AppMenuItem.submenu(ref.locationLabel + " · " + ref.name) { actions(ref) }
                        }
                    }
                }
            }
        } label: {
            Text("+\(hidden.count)").font(.system(size: zoom(10), weight: .semibold))
                .monospacedDigit()
                .padding(.horizontal, zoom(4))
                .padding(.vertical, zoom(2))
                .foregroundStyle(theme.workspace.secondary)
                .background(theme.workspace.selection.opacity(0.65), in: RoundedRectangle(cornerRadius: zoom(4)))
        }
        .fixedSize().layoutPriority(1)
        .accessibilityLabel("Show \(hidden.count) more labels")
        .help("Show other branches and tags at this commit")
    }

}

private struct BranchDeletePrompt: View {
    @Environment(\.appZoomLevel) private var zoom
    let choice: BranchDeletion
    let confirm: (BranchDeletion, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reviewed: BranchDeletion?
    @State private var allowUnmerged = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(14)) {
            Text(choice.title + "?").font(zoom.font(.title3).bold())
            if let tree = choice.worktree {
                Label(tree.id.path, systemImage: "externaldrive").textSelection(.enabled)
                Text("Git will remove this worktree folder and its contents.").foregroundStyle(.secondary)
            }
            if let branch = choice.local {
                Label(branch.name + " · " + branch.commitID.prefix(10), systemImage: branch.kind.icon)
                Toggle("Allow deletion if the local branch has unmerged commits", isOn: $allowUnmerged)
                    .toggleStyle(.checkbox)
            }
            if let remote = reviewed?.remote, let ref = choice.remoteRef {
                Label(remote.remote + " / " + remote.name + " · " + ref.commitID.prefix(10), systemImage: "network")
                Text("This deletes the branch on the remote for everyone using it.").foregroundStyle(.secondary)
            }
            if let error { GitErrorDetails(title: "Couldn’t review branch deletion", message: error) }
            else if reviewed == nil { ProgressView().controlSize(.small) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Delete", role: .destructive) {
                    guard let reviewed else { return }
                    dismiss()
                    confirm(reviewed, allowUnmerged)
                }.disabled(reviewed == nil)
            }
        }.padding(zoom(22)).frame(width: zoom(460))
        .task(id: choice.id) {
            do { reviewed = try await choice.reviewed() }
            catch { self.error = error.localizedDescription }
        }
    }
}

private struct StashInspector: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let stash: GitStash
    let root: URL
    let revealingBase: Bool
    let revealBase: () -> Void
    let open: (DiffRequest.Source, CommitFile) -> Void

    private struct Section: Identifiable {
        let part: StashPart
        let files: [CommitFile]
        var id: StashPart.Kind { part.kind }

        func filtered(by query: String) -> Self {
            guard !query.isEmpty else { return self }
            return Self(part: part, files: files.filter {
                $0.path.localizedStandardContains(query) || ($0.originalPath?.localizedStandardContains(query) ?? false)
            })
        }
    }
    private static let pageSize = 150
    @State private var sections: [Section]?
    @State private var filter = ""
    @State private var pages: [StashPart.Kind: Int] = [:]
    @State private var error: String?

    var body: some View {
        WorkspaceScrollView {
            LazyVStack(alignment: .leading, spacing: zoom(10)) {
                Label(stash.displayName, systemImage: "tray.full").font(zoom.font(.headline))
                    .textSelection(.enabled)
                Text(stash.selector + " · " + String(stash.id.prefix(10)))
                    .font(zoom.font(.caption).monospaced()).foregroundStyle(.secondary)
                HStack(spacing: zoom(8)) {
                    Button("Reveal Base Commit", systemImage: "scope", action: revealBase)
                        .disabled(revealingBase)
                    if revealingBase { ProgressView().controlSize(.small) }
                }.font(zoom.font(.caption))
                Divider()
                if let sections {
                    files(in: sections)
                } else if let error { GitErrorDetails(title: "Couldn’t read stash", message: error) }
                else { ProgressView().controlSize(.small) }
            }.padding(zoom(12)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: stash.id) {
            do {
                var result: [Section] = []
                for part in stash.parts {
                    let files = try await GitHistory.files(in: root, comparing: part.trees, maximumOutputBytes: 16 * 1024 * 1024)
                    try Task.checkCancellation()
                    if !files.isEmpty { result.append(Section(part: part, files: files)) }
                }
                sections = result
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }

    @ViewBuilder
    private func files(in sections: [Section]) -> some View {
        if sections.contains(where: { $0.files.count > Self.pageSize }) {
            TextField("Filter stash files", text: $filter)
                .font(zoom.font(.caption))
                .onChange(of: filter) { pages.removeAll() }
        }
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = sections.map { $0.filtered(by: query) }.filter { !$0.files.isEmpty }
        if matches.isEmpty {
            Text(sections.isEmpty ? "This stash contains no file changes." : "No stash files match your filter.")
                .foregroundStyle(.secondary)
        }
        ForEach(matches) { section in
            let page = min(pages[section.id, default: 0], (section.files.count - 1) / Self.pageSize)
            let start = page * Self.pageSize
            let end = min(start + Self.pageSize, section.files.count)
            Text("\(section.part.kind.rawValue) files (\(section.files.count))").font(zoom.font(.caption).weight(.semibold))
            if section.files.count > Self.pageSize {
                HStack {
                    Button("Previous", systemImage: "chevron.left") { pages[section.id] = page - 1 }.disabled(page == 0)
                    Text("\(start + 1)–\(end) of \(section.files.count)").monospacedDigit()
                    Button("Next", systemImage: "chevron.right") { pages[section.id] = page + 1 }.disabled(end == section.files.count)
                }.font(zoom.font(.caption))
            }
            ForEach(section.files[start..<end]) { file in
                fileRow(file, part: section.part)
            }
        }
    }

    private func fileRow(_ file: CommitFile, part: StashPart) -> some View {
        let path = formatPath(file.path, original: file.originalPath)
        return Button { open(.stash(part), file) } label: {
            HStack(spacing: zoom(5)) {
                Image(systemName: file.status.icon).foregroundStyle(statusColor(file.status, using: theme))
                Text(path).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: zoom(2))
            }.frame(minHeight: zoom(22)).contentShape(Rectangle())
        }.buttonStyle(.plain).font(zoom.font(.caption)).help(path)
        .appContextMenu {
            AppMenuItem("Open Diff", systemImage: "rectangle.split.2x1") { open(.stash(part), file) }
            fileLocationMenu(root: root, path: file.path)
        }
    }
}
