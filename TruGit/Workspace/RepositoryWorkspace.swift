import AppKit
import SwiftUI

struct RepositoryWorkspace: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Bindable var tab: RepositoryTab
    let sidebarExpanded: Bool
    let canChangeBranch: Bool
    let openWorktree: (URL) -> Void
    let selectTab: (URL) -> Void
    let refresh: () -> Void
    let repoTabs: [RepositoryTab]
    let openRepository: () -> Void
    let performBranchAction: (GitBranchAction) -> Void
    @AppStorage("repositorySidebarWidth") private var sidebarWidth: Double = 224
    @AppStorage("sidebarBranchOrder") private var branchOrder: SidebarBranchOrder = .ascending
    @AppStorage("pinnedBranchesByRepository") private var savedBranchPins = Data()
    @State private var hoveredBranchID: String?
    @State private var draggingSidebar: CGFloat?
    @State private var searching = false
    @State private var pushBranch: RepositoryReference?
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
            if tab.selection == .pullRequests {
                PullRequestsView(root: tab.root, remotes: snapshot.remotes, branch: snapshot.repository.branch) {
                    tab.selection = .history
                }
            } else {
                commandBar
                if let destination = tab.pushingTo {
                    HStack(spacing: zoom(7)) {
                        ProgressView().controlSize(.small)
                        Text("Pushing to " + destination + "…")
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
                            sidebar.frame(width: zoom(width))
                            WidthDivider(label: "Sidebar width", width: width, limits: limits) { value, finished in
                                if finished { sidebarWidth = value; draggingSidebar = nil }
                                else { draggingSidebar = value }
                            }.frame(width: zoom(8))
                        }
                        detail.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .tint(theme.workspace.accent)
        .navigationTitle(tab.title)
        .navigationSubtitle(snapshot.repository.branch)
        .onChange(of: snapshot.references, initial: true) {
            if case .reference = tab.selection, selectedReference == nil {
                tab.selection = .history
            }
        }
        .onChange(of: tab.referenceFilter) { collapsedSearchGroups.removeAll() }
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
            tab.diff = nil
            if let reference = selectedReference {
                tab.commitJump = CommitJump(commitID: reference.commitID)
            }
        }
        .alert(branchDraft?.title ?? "Create Branch", isPresented: namingBranch, presenting: branchDraft) { draft in
            TextField("Branch name", text: $newBranchName)
            Button("Create and Switch") {
                performBranchAction(draft.action(named: trimmedBranchName))
            }
            .disabled(trimmedBranchName.isEmpty || branchNameTaken || !canMoveBranches)
            Button("Cancel", role: .cancel) {}
        } message: { draft in
            Text(branchNameTaken ? draft.message + " A local branch already uses that name. Enter a different name." : draft.message)
        }
        .alert("Delete Stash?", isPresented: Binding(get: { stashToDelete != nil }, set: { if !$0 { stashToDelete = nil } }),
               presenting: stashToDelete) { stash in
            Button("Delete Stash", role: .destructive) { performBranchAction(.stashEntry(.delete, stash)) }
            Button("Cancel", role: .cancel) {}
        } message: { stash in
            Text("Remove \(stash.selector) “\(stash.displayName)” from this repository’s stash list?")
        }
        .alert("Couldn’t Reveal Base Commit",
               isPresented: Binding(get: { stashRevealError != nil }, set: { if !$0 { stashRevealError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(stashRevealError ?? "")
        }
        .alert("Delete Local Tag?", isPresented: confirmingTagDeletion, presenting: tagToDelete) { tag in
            Button("Delete Local Tag", role: .destructive) {
                if canMoveBranches { performBranchAction(.deleteLocalTag(tag)) }
            }
            .disabled(!canMoveBranches)
            Button("Cancel", role: .cancel) {}
        } message: { tag in
            Text("Delete “\(tag.name)” from this local repository?")
        }
        .sheet(item: $publishBranch) { branch in
            PublishBranchSheet(branch: branch, remotes: snapshot.remotes) { remote, url in
                performBranchAction(.publish(branch, remote: remote, newURL: url))
            }
            .appZoomTypography()
        }
        .sheet(item: $tagTarget) { point in
            CreateTagSheet(point: point, tags: Set(snapshot.references.filter { $0.kind == .tag }.map(\.name)),
                           remotes: snapshot.remotes) { performBranchAction(.revision($0)) }
                .appZoomTypography()
        }
        .sheet(item: $remoteTagReview) { review in
            DeleteRemoteTagSheet(review: review, canDelete: canMoveBranches && tab.root == review.root) { deletion in
                guard canMoveBranches, tab.root == review.root else { return }
                performBranchAction(.deleteRemoteTag(deletion))
            }
            .appZoomTypography()
        }
        .sheet(item: $deleting) { choice in
            BranchDeletePrompt(choice: choice) { deletion, force in
                performBranchAction(.deleteBranch(deletion, forceLocal: force))
            }
            .appZoomTypography()
        }
        .sheet(item: $commitBatch) { batch in
            CommitBatchSheet(batch: batch, otherWorktree: snapshot.otherWorktree, addFromGraph: pickMoreCommits) { performBranchAction(.revision($0)) }
                .appZoomTypography()
        }
        .sheet(item: $mergeReview) { review in
            MergeBranchesSheet(review: review, root: tab.root, current: snapshot.repository.branch, otherWorktree: snapshot.otherWorktree,
                               canMerge: canMoveBranches) { performBranchAction(.revision($0)) }
                .appZoomTypography()
        }
        .sheet(item: $revisionReview) { review in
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
        HStack(spacing: zoom(9)) {
            Menu {
                ForEach(repoTabs) { other in Button(other.title) { selectTab(other.id) } }
                Divider()
                Button("Add Repository…", action: openRepository)
            } label: { Text(tab.title).font(zoom == .percent100 ? nil : zoom.font(.callout).weight(.semibold)) }
            .modifier(SelectorStyle(caption: "Repository", value: tab.title))
            Image(systemName: "chevron.right").font(zoom.font(.caption2)).foregroundStyle(.tertiary)
            Menu {
                if let current {
                    Button("Show Checked-Out Branch in Graph", systemImage: "scope") { selectReference(current) }
                    Divider()
                }
                ForEach(snapshot.references.filter { $0.kind == .local }) { ref in
                    Button { checkout(ref) } label: {
                        if snapshot.isCheckedOut(ref) { Label(ref.name, systemImage: "checkmark") }
                        else { Text(ref.name) }
                    }
                    .disabled(!canMoveBranches)
                }
            } label: {
                Text(snapshot.repository.branch).lineLimit(1).truncationMode(.middle)
                    .font(zoom == .percent100 ? nil : zoom.font(.callout).weight(.semibold))
            }
            .modifier(SelectorStyle(caption: current == nil && snapshot.repository.headID != nil ? "Revision" : "Checked out",
                                    value: snapshot.repository.branch))
            .help(snapshot.repository.branch)
            Spacer(minLength: zoom(4))
            Group {
                barButton("Undo", "arrow.uturn.backward", "Undo the last branch switch", enabled: valid(tab.switchUndo)) {
                    if let step = tab.switchUndo { performBranchAction(step.action) }
                }
                barButton("Redo", "arrow.uturn.forward", "Redo the branch switch", enabled: valid(tab.switchRedo)) {
                    if let step = tab.switchRedo { performBranchAction(step.action) }
                }
                barButton("Pull", "arrow.down.to.line", "Fast-forward from the upstream branch", enabled: canMoveBranches && current?.upstreamID != nil) { if let current { performBranchAction(.pull(current)) } }
                barButton("Push", "arrow.up.to.line", pushHelp(for: toolbarPushBranch), enabled: canMoveBranches && toolbarPushBranch != nil) {
                    if let branch = toolbarPushBranch { requestPush(branch) }
                }
                barButton("Branch", "arrow.triangle.branch", "Create a branch at HEAD", enabled: canMoveBranches && current != nil) {
                    if let current { nameBranch(.create(current)) }
                }
                barButton("Merge", RevisionOperation.merge.icon, "Merge one branch into another",
                          enabled: canMoveBranches && snapshot.canMergeBranches()) {
                    if let selectedReference, tab.historySelection == .commit(selectedReference.commitID),
                       snapshot.canMergeBranches(from: selectedReference) {
                        showMerge(from: selectedReference)
                    } else {
                        showMerge()
                    }
                }
                barButton("Tag", "tag", "Create a tag at the current commit", enabled: canTagHead, action: tagHead)
                barButton("Stash", "tray.and.arrow.down", "Stash tracked and untracked changes", enabled: canMoveBranches && !snapshot.repository.changes.isEmpty && !hasConflicts) { performBranchAction(.stash) }
                barButton("Pop", "tray.and.arrow.up", "Apply the latest stash", enabled: canMoveBranches && !snapshot.stashes.isEmpty && !hasConflicts) {
                    if let latest = snapshot.stashes.first { performBranchAction(.stashEntry(.pop, latest)) }
                }
            }
            Rectangle().fill(theme.workspace.divider).frame(width: 1, height: zoom(23))
            barButton("Terminal", "terminal", "Open Terminal in this repository") {
                if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
                    NSWorkspace.shared.open([tab.root], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
                }
            }
            Spacer(minLength: zoom(4))
            Menu {
                if let current {
                    Button("Branch Actions…", systemImage: "arrow.triangle.branch") { showActions(RevisionPoint(current)) }
                        .disabled(!canMoveBranches)
                }
                if let branch = toolbarPushBranch, snapshot.forcePushTarget(for: branch) != nil {
                    Button("Force Push with Lease…", systemImage: RevisionOperation.forcePush.icon) {
                        showActions(RevisionPoint(branch), preferred: .forcePush)
                    }.disabled(!canMoveBranches)
                }
                if !snapshot.remotes.isEmpty { remoteTagDeleteButton() }
                Button("Fetch All Remotes", systemImage: "arrow.down.to.line") { performBranchAction(.fetch) }.disabled(!canChangeBranch)
                Button("Refresh Repository", action: refresh).disabled(!canChangeBranch)
                Button("Reveal Repository in Finder") { NSWorkspace.shared.activateFileViewerSelecting([tab.root]) }
                Button("Copy Repository Path") { copyGitText(tab.root.path) }
            } label: { barLabel("Actions", "slider.horizontal.3") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .padding(.horizontal, zoom(4)).frame(minHeight: zoom(36))
            .modifier(WorkspaceRowSurface())
            barButton("Search", "magnifyingglass", "Search all branches by commit message") { searching.toggle() }
                .popover(isPresented: $searching) {
                    CommitSearch(root: tab.root) { commit in
                        tab.diff = nil
                        tab.commitJump = CommitJump(commitID: commit.id)
                        searching = false
                    }
                    .appZoomTypography()
                }
        }
        .padding(.horizontal, zoom(12)).frame(height: zoom(46))
        .background(theme.workspace.panel)
        .confirmationDialog("Push “" + (pushBranch?.name ?? "") + "” to “" + (pushBranch?.upstreamTarget?.displayName ?? "") + "”?", isPresented: Binding(
            get: { pushBranch != nil }, set: { if !$0 { pushBranch = nil } }
        ), titleVisibility: .visible, presenting: pushBranch) { branch in
            Button("Push") { performBranchAction(.push(branch)) }
            if snapshot.forcePushTarget(for: branch) != nil {
                Button("Force Push with Lease…") { showActions(RevisionPoint(branch), preferred: .forcePush) }
            }
        }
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

    private func pushHelp(for branch: RepositoryReference?) -> String {
        if snapshot.repository.headID == nil && branch == nil { return "Create the first commit to push this branch" }
        guard let branch else { return "Select a local branch to push" }
        if let upstream = branch.pushUpstream { return "Push “" + branch.name + "” to " + upstream.displayName }
        if snapshot.remotes.count == 1 { return "Publish “" + branch.name + "” to " + snapshot.remotes[0] }
        return "Choose a remote to publish “" + branch.name + "”"
    }

    private func requestPush(_ branch: RepositoryReference) {
        guard canMoveBranches, branch.kind == .local else { return }
        if branch.pushUpstream != nil {
            pushBranch = branch
        } else if branch.upstreamID == nil, snapshot.remotes.count == 1, let remote = snapshot.remotes.first {
            performBranchAction(.publish(branch, remote: remote))
        } else {
            publishBranch = branch
        }
    }

    private func valid(_ step: SwitchStep?) -> Bool {
        canMoveBranches && step != nil && step?.from == snapshot.repository.branch && step?.head == snapshot.repository.headID
    }

    private func barLabel(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: zoom(2)) {
            Image(systemName: symbol)
                .font(.system(size: zoom(14), weight: .medium))
                .frame(height: zoom(17))
                .accessibilityHidden(true)
            Text(title).font(.system(size: zoom(10), weight: .medium)).lineLimit(1)
        }
        .padding(.horizontal, zoom(3))
        .frame(minWidth: zoom(35), minHeight: zoom(36))
    }

    private func barButton(_ title: String, _ symbol: String, _ help: String, enabled: Bool = true,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) { barLabel(title, symbol).modifier(WorkspaceRowSurface()) }
            .buttonStyle(WorkspaceToolbarButtonStyle())
            .disabled(!enabled).help(help)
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

    private var confirmingTagDeletion: Binding<Bool> {
        Binding(get: { tagToDelete != nil }, set: { if !$0 { tagToDelete = nil } })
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
        Group {
            HistoryView(snapshot: snapshot, pins: pinnedBranches, togglePin: toggleBranchPin,
                        selectedReference: selectedReference, pendingCommitBatch: tab.pendingCommitBatch, resumeBatchReview: resumeBatchReview, selection: $tab.historySelection,
                        jump: $tab.commitJump, worktreeFileCommit: tab.worktreeFileCommit, onSelectReference: selectReference, onCheckout: checkout, onTrack: { nameBranch(.track($0)) }, onPush: requestPush, onDrop: proposeDrop, openBatch: { commitBatch = $0 }, openActions: { source, preferred in showActions(source, preferred: preferred) }, createTag: { tagTarget = $0 }, canAct: canMoveBranches, referenceMenu: referenceActions, deletionChoices: deletionChoices, requestDelete: { deleting = $0 },
                        selectStash: selectStash, stashMenuItems: stashMenuItems, revealStashBase: revealStashBase,
                        revealingStash: stashRevealRequest?.id, showsDiff: tab.diff != nil,
                        center: { if let diff = tab.diff { diffView(diff) } },
                        worktree: {
                            WorktreePanel(repository: snapshot.repository, branchColor: snapshot.colors.currentBranchColor(using: theme),
                                          draft: $tab.commitDraft, branch: current, remotes: snapshot.remotes,
                                          canCombine: canMoveBranches && (current != nil || snapshot.repository.headID == nil),
                                          busy: !canChangeBranch, commitActivity: tab.commitActivity, pushing: tab.pushingTo != nil,
                                          canPush: canMoveBranches && current != nil, pushHelp: pushHelp(for: current),
                                          push: { if let current { requestPush(current) } },
                                          openChange: openWorkingTreeDiff,
                                          perform: { performBranchAction(.worktree($0)) })
                        }) { source, file in
                let request = DiffRequest(root: tab.root, path: file.path,
                                          originalPath: file.originalPath, source: source)
                tab.diff = DiffSelection(request: request, sources: [source])
            }
        }
    }

    private func openWorkingTreeDiff(_ change: FileChange, preferred: DiffRequest.Source?) {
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

    private var sidebar: some View {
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
            referenceSearch

            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: zoom(2)) {
                    navigationRow("All Commits", icon: "clock.arrow.circlepath", selection: .history)
                    navigationRow("Pull Requests", icon: "arrow.triangle.pull", selection: .pullRequests)
                    if !pinned.isEmpty {
                        sidebarGroup("Pinned Branches", "pin.fill", count: pinned.count, compactTitle: "Pinned",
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
                    sidebarGroup("Worktrees", "externaldrive", count: snapshot.worktrees.count, expanded: sectionExpansion("worktrees")) {
                        ForEach(snapshot.worktrees) { item in
                            let active = item.id == tab.root
                            Button { openWorktree(item.id) } label: {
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
                            .contextMenu {
                                if let ref = snapshot.references.first(where: { $0.kind == .local && $0.name == item.branch }) {
                                    deletionMenu(ref)
                                }
                            }
                        }
                    }
                    sidebarGroup("Stashes", "tray", count: snapshot.stashes.count, expanded: sectionExpansion("stashes")) {
                        ForEach(snapshot.stashes, id: \.self) { stash in
                            let selected = tab.historySelection == .stash(stash.id)
                            Button { selectStash(stash) } label: {
                                sidebarRowLabel(stash.displayName, icon: "tray.full") {}
                                    .modifier(WorkspaceRowSurface(selected: selected))
                            }.buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : []).help(stash.displayName)
                            .contextMenu { stashActions(stash) }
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
                .font(zoom.font(.callout))
                .padding(.horizontal, zoom(9))
                .padding(.bottom, zoom(10))
            }

            sidebarFooter
        }
        .background(theme.workspace.sidebar)
    }

    private var sidebarFooter: some View {
        Label(snapshot.repository.root.path, systemImage: "folder")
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

    @ViewBuilder
    private func stashActions(_ stash: GitStash) -> some View {
        Button("Reveal Base Commit", systemImage: "scope") { revealStashBase(stash) }
        Divider()
        StashMenuButtons(items: stashMenuItems(stash))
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
    private func sidebarGroup<Rows: View, HeaderMenu: View>(_ title: String, _ icon: String, count: Int, compactTitle: String? = nil,
                                          expanded: Binding<Bool>, @ViewBuilder headerMenu: () -> HeaderMenu = { EmptyView() },
                                          @ViewBuilder rows: () -> Rows) -> some View {
        Button { expanded.wrappedValue.toggle() } label: {
            HStack(spacing: zoom(7)) {
                Image(systemName: expanded.wrappedValue ? "chevron.down" : "chevron.right")
                    .font(.system(size: zoom(8), weight: .semibold))
                    .foregroundStyle(.tertiary).frame(width: zoom(9))
                Image(systemName: icon).frame(width: zoom(14))
                ViewThatFits(in: .horizontal) {
                    Text(title).fixedSize()
                    if let compactTitle { Text(compactTitle).fixedSize() }
                    Text(title).lineLimit(1)
                }
                Spacer(minLength: zoom(4))
                Text(count, format: .number)
                    .font(zoom.font(.caption2).weight(.medium).monospacedDigit())
                    .padding(.horizontal, zoom(5))
                    .frame(minWidth: zoom(20), minHeight: zoom(17))
                    .background(theme.workspace.panel, in: RoundedRectangle(cornerRadius: zoom(4)))
            }
            .font(zoom.font(.caption).weight(.semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, zoom(7)).frame(height: zoom(27))
            .modifier(WorkspaceRowSurface())
        }
        .buttonStyle(.plain).padding(.top, zoom(9))
        .accessibilityLabel(title + ", " + String(count))
        .accessibilityValue(expanded.wrappedValue ? "Expanded" : "Collapsed")
        .contextMenu { headerMenu() }
        if expanded.wrappedValue { rows() }
    }

    private func navigationRow(_ title: String, icon: String, selection: RepositorySelection) -> some View {
        let isStash = tab.historySelection?.stashID != nil
        let selected = tab.selection == selection && (!isStash || selection == .pullRequests)
        return Button {
            if isStash && selection == .history {
                if let head = snapshot.repository.headID { tab.commitJump = CommitJump(commitID: head) }
                else { tab.showWorkInProgress() }
            }
            tab.selection = selection
            tab.diff = nil
        } label: {
            sidebarRowLabel(title, icon: icon, emphasized: selected) {}
                .fontWeight(.medium)
                .modifier(WorkspaceRowSurface(selected: selected))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func sidebarRowLabel<Accessory: View>(_ title: String, icon: String, emphasized: Bool = false,
                                                  @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: zoom(8)) {
            Image(systemName: icon)
                .font(.system(size: zoom(12), weight: .medium))
                .foregroundStyle(emphasized ? theme.workspace.accent : .secondary)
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

    private var referenceSearch: some View {
        HStack(spacing: zoom(5)) {
            referenceFilterField
            Menu {
                Picker("Branch Sort Order", selection: $branchOrder) {
                    ForEach(SidebarBranchOrder.allCases, id: \.self) { order in
                        Text("Name " + order.label).tag(order)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Text(branchOrder.label).font(zoom.font(.caption2).weight(.semibold))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .frame(minWidth: zoom(33), minHeight: zoom(28))
            .background(theme.workspace.panel, in: RoundedRectangle(cornerRadius: zoom(6)))
            .modifier(WorkspaceRowSurface())
            .accessibilityLabel("Sort branches")
            .accessibilityValue(branchOrder.label)
            .help("Sort branches by name")
        }
        .padding(.horizontal, zoom(9))
        .padding(.top, zoom(11))
        .padding(.bottom, zoom(8))
    }

    private var referenceFilterField: some View {
        HStack(spacing: zoom(6)) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField("Filter branches and tags", text: $tab.referenceFilter, prompt: Text("Filter refs"))
                .textFieldStyle(.plain)
                .lineLimit(1)

            if !tab.referenceFilter.isEmpty {
                Button {
                    tab.referenceFilter = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear branch filter")
            }
        }
        .font(zoom.font(.caption))
        .padding(.horizontal, zoom(8))
        .frame(height: zoom(28))
        .background(theme.workspace.history.opacity(0.65), in: RoundedRectangle(cornerRadius: zoom(6)))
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
        let icon = kind == .remote ? "cloud" : kind == .local ? "laptopcomputer" : kind.icon
        return sidebarGroup(kind == .tag ? "Tags" : kind.label,
                            icon, count: badges.count, expanded: isExpanded, headerMenu: {
            if kind == .tag {
                Button("Create Tag…", systemImage: "tag", action: tagHead).disabled(!canTagHead)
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
        CGFloat(min(depth, 5)) * 14
    }

    private func branchFolderLabel(_ folder: SidebarBranchRow.Folder, kind: RepositoryReference.Kind, isFiltering: Bool) -> some View {
        let expanded = branchFolderExpansion(folder.path, kind: kind, isFiltering: isFiltering)
        let containsHiddenCurrent = folder.containsCurrentBranch && !expanded.wrappedValue
        let hiddenBehindCount = expanded.wrappedValue ? 0 : folder.behindBranchCount
        let status = hiddenBehindCount == 1 ? "1 branch behind" : "\(hiddenBehindCount) branches behind"
        let expansionStatus = expanded.wrappedValue ? "Expanded" : "Collapsed"
        let accessibilityStatus = hiddenBehindCount > 0 ? expansionStatus + ", " + status : expansionStatus
        return Button { expanded.wrappedValue.toggle() } label: {
            HStack(spacing: zoom(6)) {
                Image(systemName: expanded.wrappedValue ? "chevron.down" : "chevron.right")
                    .font(.system(size: zoom(8), weight: .semibold)).frame(width: zoom(9)).foregroundStyle(.tertiary)
                Image(systemName: "folder").font(.system(size: zoom(12)))
                    .foregroundStyle(.secondary).frame(width: zoom(14))
                Text(verbatim: folder.name).lineLimit(1).fontWeight(.medium)
                Spacer(minLength: zoom(2))
                if hiddenBehindCount > 0 { sidebarStatusIcon("arrow.down", color: .secondary) }
                if containsHiddenCurrent {
                    sidebarStatusIcon("checkmark.circle.fill", color: theme.workspace.accent)
                }
            }
            .foregroundStyle(containsHiddenCurrent ? theme.workspace.accent : Color.primary.opacity(0.9))
            .padding(.horizontal, zoom(7))
            .frame(height: zoom(25))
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
        let icon = pinned || ref.kind == .tag ? ref.kind.icon : "arrow.triangle.branch"
        let status = [pinned ? "Pinned" : nil, badge.behindDetail].compactMap { $0 }.joined(separator: ", ")
        let hint = [ref.name, location, badge.behindDetail, String(ref.commitID.prefix(7))]
            .compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: zoom(7)) {
            Image(systemName: icon)
                .font(.system(size: zoom(11), weight: .medium))
                .frame(width: zoom(14))
                .foregroundStyle(isCurrent ? theme.workspace.accent : .secondary)
            Text(verbatim: displayName ?? badge.name)
                .lineLimit(1)
                .truncationMode(pinned ? .middle : .tail)
            Spacer(minLength: 0)
            if isCurrent { sidebarStatusIcon("checkmark.circle.fill", color: theme.workspace.accent) }
        }
        .fontWeight(isCurrent ? .semibold : .regular)
        .foregroundStyle(.primary)
        .padding(.leading, zoom(23))
        .frame(maxWidth: .infinity, minHeight: zoom(25), alignment: .leading)
        .contentShape(Rectangle())
        .modifier(BranchDragControl(reference: ref, repository: tab.root, onSelect: selectReference, onCheckout: checkout, onDrop: proposeDrop))
        .contextMenu { referenceActions(ref) }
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

    @ViewBuilder
    private func referenceActions(_ reference: RepositoryReference) -> some View {
        if let upstream = snapshot.incomingUpstream(for: reference) {
            Button("Show Upstream in Graph", systemImage: "arrow.down.to.line") { selectReference(upstream) }
        }
        if reference.kind != .tag {
            let pinned = pinnedBranches.contains { $0.id == reference.id }
            Button(pinned ? "Unpin Branch" : "Pin Branch", systemImage: pinned ? "pin.slash" : "pin") {
                toggleBranchPin(reference)
            }
            Divider()
        }
        if let title = snapshot.switchTitle(for: reference) {
            Button(title, systemImage: "arrow.triangle.branch") { checkout(reference) }
                .disabled(!canMoveBranches || snapshot.checkoutBranch(for: reference).map(snapshot.isCheckedOut) == true)
        }
        if reference.kind == .local {
            Button(reference.pushUpstream == nil ? "Publish Branch" : "Push Branch", systemImage: "arrow.up.to.line") {
                requestPush(reference)
            }.disabled(!canMoveBranches)
        }
        if reference.kind != .tag {
            Button("Merge “" + reference.name + "” into…", systemImage: RevisionOperation.merge.icon) {
                showMerge(from: reference)
            }.disabled(!canMoveBranches || !snapshot.canMergeBranches(from: reference))
        }
        Button("Branch Actions…", systemImage: "arrow.triangle.branch") { showActions(RevisionPoint(reference)) }
            .disabled(!canMoveBranches)
        if snapshot.forcePushTarget(for: reference) != nil {
            Button("Force Push with Lease…", systemImage: RevisionOperation.forcePush.icon) {
                showActions(RevisionPoint(reference), preferred: .forcePush)
            }.disabled(!canMoveBranches)
        }
        if let current {
            Button("Cherry-pick Tip onto " + current.name + "…", systemImage: "arrow.down.to.line") {
                showActions(RevisionPoint(commit: reference.commitID), target: RevisionPoint(current), preferred: .cherryPick)
            }.disabled(!canMoveBranches || reference.commitID == current.commitID)
        }
        if let destination = current ?? snapshot.references.first(where: { $0.kind == .local }) {
            Button("Revert Tip Commit on “" + destination.name + "”…", systemImage: RevisionOperation.revert.icon) {
                showActions(RevisionPoint(reference), target: RevisionPoint(destination), preferred: .revert)
            }.disabled(!canMoveBranches)
            Button("Reset “" + destination.name + "” to This Tip…", systemImage: RevisionOperation.reset.icon) {
                showActions(RevisionPoint(reference), target: RevisionPoint(destination), preferred: .reset)
            }.disabled(!canMoveBranches)
        }
        Divider()
        if reference.kind != .tag, let current, current.id != reference.id {
            Button("Rebase \(current.name) onto This Branch…", systemImage: "arrow.turn.up.right") {
                showActions(RevisionPoint(current), target: RevisionPoint(reference), preferred: .rebase)
            }
            .disabled(!canMoveBranches)
        }

        Button("Create Tag Here…", systemImage: "tag") { tagTarget = RevisionPoint(reference) }
            .disabled(!canMoveBranches)
        if reference.kind == .tag && !snapshot.remotes.isEmpty {
            Menu("Push Tag to…") {
                ForEach(snapshot.remotes, id: \.self) { remote in
                    Button(remote) { performBranchAction(.pushTag(reference, remote: remote)) }
                }
            }.disabled(!canMoveBranches)
        }
        Button("Create Branch from Here…", systemImage: "plus") {
            nameBranch(.create(reference))
        }
        .disabled(!canMoveBranches)
        Divider()
        Button(reference.kind == .tag ? "Jump to Tagged Commit" : "Jump to Branch Tip",
               systemImage: "scope") {
            tab.selection = .reference(reference.id)
            tab.diff = nil
            tab.commitJump = CommitJump(commitID: reference.commitID)
        }
        Button(reference.kind == .tag ? "Copy Tag Name" : "Copy Branch Name",
               systemImage: "doc.on.doc") {
            copy(reference.name)
        }
        Button("Copy Commit Hash", systemImage: "number") {
            copy(reference.commitID)
        }
        Divider()
        if reference.kind == .tag {
            Button("Delete Local Tag…", systemImage: "trash", role: .destructive) { tagToDelete = reference }
                .disabled(!canMoveBranches || reference.tagObjectID == nil)
            if !snapshot.remotes.isEmpty { remoteTagDeleteButton(preferredTag: reference.name) }
        } else {
            deletionMenu(reference)
        }
    }

    private func remoteTagDeleteButton(preferredTag: String? = nil) -> some View {
        Button("Delete Remote Tag…", systemImage: "trash") {
            remoteTagReview = RemoteTagReview(root: tab.root, remotes: snapshot.remotes, preferredTag: preferredTag)
        }
        .disabled(!canMoveBranches)
    }

    private func deletionChoices(_ ref: RepositoryReference) -> [BranchDeletion] {
        canMoveBranches ? BranchDeletion.choices(for: ref, in: snapshot) : []
    }

    private func deletionMenu(_ ref: RepositoryReference) -> some View {
        let choices = deletionChoices(ref)
        return Menu("Delete…") {
            ForEach(choices) { choice in
                Button(choice.title + "…", role: .destructive) { deleting = choice }
            }
        }.disabled(choices.isEmpty)
    }

    private func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }



}

private struct IntegrationBar: View {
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
            Button("Continue \(integration.title)") {
                perform(.continueIntegration(integration))
            }
            .disabled(hasConflicts || isBusy)
            if integration != .merge {
                Button("Skip commit…") { confirmingSkip = true }
                    .disabled(isBusy)
                    .confirmationDialog("Skip this commit and its changes?", isPresented: $confirmingSkip, titleVisibility: .visible) {
                        Button("Skip commit", role: .destructive) { perform(.skipIntegration(integration)) }
                        Button("Cancel", role: .cancel) {}
                    }
            }
            Button("Abort…") { confirmingAbort = true }
                .disabled(isBusy)
        }
        .padding(.horizontal, zoom(12))
        .padding(.vertical, zoom(8))
        .background(theme.workspace.panel)
        .confirmationDialog("Abort \(integration.title)?", isPresented: $confirmingAbort,
                            titleVisibility: .visible) {
            Button("Abort \(integration.title)", role: .destructive) {
                perform(.abortIntegration(integration))
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Git will discard conflict resolutions from this \(integration.rawValue).")
        }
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

private struct HistoryView<ReferenceMenu: View, Center: View, Worktree: View>: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(AvatarPreferences.self) private var avatars
    @Environment(\.appTheme) private var theme
    private struct LoadRequest: Equatable {
        let snapshot: UUID
        let maximum: Int
        let pinnedTips: [String]
    }

    let snapshot: RepositorySnapshot
    let pins: [RepositoryReference]
    let togglePin: (RepositoryReference) -> Void
    let selectedReference: RepositoryReference?
    let pendingCommitBatch: CommitBatch?
    let resumeBatchReview: () -> Void
    @Binding var selection: HistorySelection?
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
    let referenceMenu: (RepositoryReference) -> ReferenceMenu
    let deletionChoices: (RepositoryReference) -> [BranchDeletion]
    let requestDelete: (BranchDeletion) -> Void
    let selectStash: (GitStash) -> Void
    let stashMenuItems: (GitStash) -> [StashMenuItem]
    let revealStashBase: (GitStash) -> Void
    let revealingStash: String?
    let showsDiff: Bool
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
    @State private var maximum = GitHistory.pageSize
    @State private var loadedMaximum = 0
    @State private var loadedSnapshot: UUID?
    @State private var loadedCommits: [GitCommit] = []
    @State private var scrollRequest: CommitJump?
    @State private var error: String?

    var body: some View {
        Group {
            if let graph, graph.hasWorkingTree || !graph.rows.isEmpty || !snapshot.stashes.isEmpty {
                GeometryReader { geometry in
                    let availableWidth = geometry.size.width / zoom.scale
                    let maximumWidth = max(190, availableWidth - 188)
                    let preferred = savedInspectorWidth > 0 ? savedInspectorWidth : max(294, availableWidth * 0.245)
                    let width = min(max(190, dragWidth ?? preferred), maximumWidth)
                    HStack(spacing: 0) {
                        Group {
                            if showsDiff && pendingCommitBatch == nil { center() } else { commitList(graph) }
                        }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        WidthDivider(label: "Inspector width", width: width, limits: 190...maximumWidth, growsLeft: true, resize: { proposed, finished in
                            if finished {
                                savedInspectorWidth = proposed
                                dragWidth = nil
                            } else {
                                dragWidth = proposed
                            }
                        })
                        .frame(width: zoom(8))
                        inspector(graph)
                            .frame(width: zoom(width))
                            .frame(maxHeight: .infinity)
                            .background(theme.workspace.sidebar)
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
        .task(id: LoadRequest(snapshot: snapshot.id, maximum: maximum, pinnedTips: pins.map(\.commitID))) {
            await loadHistory(maximum: maximum, pinnedTips: pins.map(\.commitID))
        }
        .onChange(of: jump) {
            focusBranchTip()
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
            if loadedSnapshot == snapshot.id && loadedMaximum == maximum {
                commits = loadedCommits
            } else {
                commits = try await GitHistory.commits(in: root, maximum: maximum)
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
            graph = loaded
            loadedCommits = commits
            loadedMaximum = maximum
            loadedSnapshot = snapshot.id
            error = nil
            switch selection {
            case .stash(let id) where snapshot.stashes.contains(where: { $0.id == id }): break
            case .workInProgress where dirty: break
            case .commit(let id) where loaded.indexByID[id] != nil: break
            case .commits(let ids):
                selection = HistorySelection.selectedCommits(loaded.parentFirst(ids))
            default: selection = dirty ? .workInProgress : loaded.rows.first.map { .commit($0.id) }
            }
            focusBranchTip()
        } catch {
            guard !Task.isCancelled else { return }
            graph = nil
            self.error = error.localizedDescription
        }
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
                historyTable(graph, columns: columns, viewportWidth: viewportWidth)
                if columns.graphScrollLimit > 0 {
                    alignedHistoryColumns(HistoryGraphFooter(columns: columns, graphOffset: scaledGraphOffset),
                                          columns: columns, viewportWidth: viewportWidth)
                }
                if graph.rows.count == loadedMaximum {
                    Button(loadedMaximum == maximum ? "Load Older Commits" : "Loading Older Commits…") {
                        maximum += GitHistory.pageSize
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.workspace.accent)
                    .disabled(loadedMaximum != maximum)
                    .padding(zoom(6))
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
                    avatarAppearance: avatars.appearance, assignAvatar: { avatars.editing = avatars.target(for: $0) },
                    historyScrolled: { historyOffset = $0 }, snapshot: snapshot, selection: $selection, jump: scrollRequest,
                    focusedReferenceID: selectedReference?.id,
                    deletionChoices: deletionChoices, requestDelete: requestDelete, checkout: onCheckout,
                    pinnedIDs: Set(pins.map(\.id)), togglePin: togglePin,
                    openActions: openActions, openBatch: openBatch, createTag: createTag,
                    selectStash: selectStash, stashMenuItems: stashMenuItems, canAct: canAct,
                    onDrop: onDrop, expandedBadges: expandedBadges) { references, colorIndex, promotion in
            BranchBadges(groups: references, snapshot: snapshot, tint: Color(nsColor: BranchColors.graph(colorIndex, using: theme)),
                         promotion: promotion, badge: referenceBadge, actions: referenceMenu)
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
                        .contextMenu { referenceMenu(ref) }
                        .accessibilityHidden(true)
                }
            }
        })
    }

    private func referenceBadge(_ badge: GraphReferenceBadge) -> some View {
        let current = !badge.isUpstreamGhost && snapshot.isCheckedOut(badge.reference)
        let focusedGhost = badge.isUpstreamGhost && selectedReference?.id == badge.reference.id
        let color = snapshot.colors.graphColor(for: badge.ghostOf ?? badge.reference, using: theme)
        let shape = RoundedRectangle(cornerRadius: zoom(4))
        let fill = current ? 0.26 : 0.10
        let background = badge.reference.kind == .tag ? Color.primary.opacity(0.07) : color.opacity(fill)
        return locationLabel(badge)
            .font(.system(size: zoom(11), weight: current ? .semibold : .medium))
            .foregroundStyle(Color.white.opacity(current ? 1 : 0.88))
            .padding(.horizontal, zoom(5))
            .padding(.vertical, zoom(1))
            .background(badge.isUpstreamGhost ? color.opacity(focusedGhost ? 0.15 : 0.04) : background, in: shape)
            .overlay {
                if badge.isUpstreamGhost {
                    shape.strokeBorder(color.opacity(focusedGhost ? 0.80 : 0.48),
                                       style: StrokeStyle(lineWidth: zoom(1), dash: [zoom(2), zoom(2)]))
                        .allowsHitTesting(false)
                } else if current {
                    shape.strokeBorder(color.opacity(0.35)).allowsHitTesting(false)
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
            CommitInspector(root: snapshot.repository.root, commit: commit, references: snapshot.references, showAll: worktreeFileCommit == id, branchInfo: {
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
    let root: URL
    let commit: GitCommit
    let references: [RepositoryReference]
    @ViewBuilder let branchInfo: () -> BranchInfo
    let viewDiff: (CommitFile) -> Void

    @AppStorage(PreferenceKey.historyTree) private var tree = true
    @AppStorage(PreferenceKey.historyDescending) private var descending = false
    @State private var all = false
    @State private var files: [CommitFile] = []
    @State private var displayed: FileHierarchy<CommitFile>?
    @State private var expanded: Set<String> = []
    @State private var error: String?

    init(root: URL, commit: GitCommit, references: [RepositoryReference], showAll: Bool,
         @ViewBuilder branchInfo: @escaping () -> BranchInfo, viewDiff: @escaping (CommitFile) -> Void) {
        self.root = root
        self.commit = commit
        self.references = references
        self.branchInfo = branchInfo
        self.viewDiff = viewDiff
        _all = State(initialValue: showAll)
    }

    var body: some View {
        WorkspaceScrollView {
            LazyVStack(alignment: .leading, spacing: zoom(10)) {
                overview
                branchInfo()
                parents

                Rectangle().fill(theme.workspace.divider).frame(height: 1)
                    .padding(.top, zoom(7))
                Text(all ? "Files at this commit" : "Changed files")
                    .font(zoom.font(.callout).weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                changedFiles
            }
            .padding(.horizontal, zoom(14))
            .padding(.top, zoom(14))
            .padding(.bottom, zoom(12))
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

    private var overview: some View {
        VStack(alignment: .leading, spacing: zoom(8)) {
            Text(commit.subject)
                .font(.system(size: zoom(18), weight: .semibold))
                .lineSpacing(zoom(2))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(commit.subject)
            metadata
            if !commit.message.isEmpty {
                Text(commit.message)
                    .font(zoom.font(.callout))
                    .foregroundStyle(.secondary)
                    .lineSpacing(zoom(3))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.top, zoom(3))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, zoom(4))
        .contextMenu {
            Button("Copy Commit SHA") { copyGitText(commit.id) }
            Button("Copy Commit Summary") { copyGitText(commit.subject) }
        }
    }

    private var metadata: some View {
        HStack(spacing: zoom(5)) {
            AuthorAvatar(name: commit.author, size: 20, identity: commit.avatarIdentity)
                .accessibilityHidden(true)
            Text(commit.author).fontWeight(.medium).help(commit.author)
            if let date = commit.date {
                metadataSeparator
                Text(date, format: .dateTime.month(.abbreviated).day().hour().minute())
                    .help(date.formatted(date: .complete, time: .shortened))
                    .layoutPriority(1)
            }
            metadataSeparator
            Text(commit.shortID)
                .monospaced()
                .foregroundStyle(theme.workspace.accent)
                .padding(.horizontal, zoom(5)).padding(.vertical, zoom(2))
                .background(theme.workspace.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: zoom(4)))
                .fixedSize()
                .help(commit.id)
                .accessibilityLabel("Commit " + commit.shortID)
                .accessibilityIdentifier("commit:  " + commit.shortID)
        }
        .font(zoom.font(.caption))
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
            DisclosureGroup(commit.parents.count > 1 ? commit.mergeRoute ?? "Merge parents" : "Parent " + String(first.prefix(7))) {
                ForEach(Array(commit.parents.enumerated()), id: \.offset) { index, parent in
                    let names = references.filter { $0.commitID == parent }.map(\.name).joined(separator: ", ")
                    Text("\(index == 0 ? "First parent" : "Merged in") · \(parent.prefix(7)) \(names)")
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(zoom.font(.caption))
            .foregroundStyle(commit.parents.count > 1 ? Color.mint : .secondary)
        }
    }

    @ViewBuilder
    private var changedFiles: some View {
        if let displayed {
            let counts = Dictionary(grouping: files, by: \.status)
            HStack(spacing: zoom(8)) {
                ForEach(counts.keys.sorted { $0.rawValue < $1.rawValue }, id: \.self) { status in
                    Label("\(counts[status]?.count ?? 0) \(status.rawValue.lowercased())", systemImage: status.icon)
                        .foregroundStyle(statusColor(status, using: theme))
                }
                if files.isEmpty { Text("No changed files").foregroundStyle(.secondary) }
            }
            .font(zoom.font(.caption))

            ViewThatFits(in: .horizontal) {
                HStack { layoutControls; Spacer(minLength: zoom(2)); allToggle }
                VStack(alignment: .leading, spacing: zoom(5)) { layoutControls; allToggle }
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

    private var allToggle: some View { Toggle("View all files", isOn: $all).toggleStyle(.checkbox).font(zoom.font(.caption)).fixedSize() }
    private var layoutControls: some View {
        HStack {
            Button { descending.toggle() } label: {
                Image(systemName: descending ? "arrow.up" : "arrow.down")
            }.buttonStyle(.plain).accessibilityLabel("Reverse file order")
            Picker("File layout", selection: $tree) {
                Label("Path", systemImage: "list.bullet").tag(false)
                Label("Tree", systemImage: "list.bullet.indent").tag(true)
            }.pickerStyle(.segmented).labelsHidden().controlSize(.small).fixedSize()
        }
    }

    private func fileRow(_ row: FileHierarchy<CommitFile>.Row) -> some View {
        Button {
            if let file = row.file { viewDiff(file) }
            else if !expanded.insert(row.path).inserted { expanded.remove(row.path) }
        } label: {
            HStack(spacing: zoom(5)) {
                Image(systemName: row.file != nil ? "doc" : expanded.contains(row.path) ? "chevron.down" : "chevron.right")
                Text(tree ? String(row.path.split(separator: "/").last ?? "") : formatPath(row.path, original: row.file?.originalPath))
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                let counts = Dictionary(grouping: row.files.filter { !$0.unchanged }, by: \.status)
                ForEach(counts.keys.sorted { $0.rawValue < $1.rawValue }, id: \.self) { status in
                    Label(row.file == nil ? "\(counts[status]?.count ?? 0)" : status.rawValue, systemImage: status.icon)
                        .font(zoom.font(.caption2)).foregroundStyle(statusColor(status, using: theme))
                }
            }.padding(.leading, tree ? zoom(CGFloat(row.path.split(separator: "/").count - 1) * 10) : 0)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).font(zoom.font(.caption)).help(row.path)
        .contextMenu {
            if let file = row.file { Button(file.unchanged ? "Open File" : "Open Diff") { viewDiff(file) } }
            FileLocationMenu(root: root, path: row.path)
            Button("Copy Commit SHA") { copyGitText(commit.id) }
        }
    }
}

private struct WorkspaceRowSurface: ViewModifier {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false
    var selected = false
    var current = false

    private var fill: Color {
        if selected { return theme.workspace.selection }
        if current { return theme.workspace.accent.opacity(hovered && isEnabled ? 0.17 : 0.10) }
        if hovered && isEnabled { return theme.workspace.accent.opacity(0.09) }
        return .clear
    }

    func body(content: Content) -> some View {
        content
            .background(fill, in: RoundedRectangle(cornerRadius: zoom(6)))
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
    }
}

private struct WorkspaceToolbarButtonStyle: ButtonStyle {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: zoom(6)).fill(theme.workspace.selection)
                }
            }
            .opacity(isEnabled ? 1 : 0.4)
    }
}

struct WidthDivider: NSViewRepresentable {
    @Environment(\.appTheme) private var theme
    @Environment(\.appZoom) private var zoom
    let label: String
    let width: CGFloat
    let limits: ClosedRange<CGFloat>
    var growsLeft = false
    var collapse: (() -> Void)? = nil
    let resize: (CGFloat, Bool) -> Void

    func makeNSView(context: Context) -> Handle { Handle() }

    func updateNSView(_ handle: Handle, context: Context) {
        if handle.theme != theme {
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
        var theme = AppTheme.trugit
        var zoomScale: CGFloat = 1
        var width: CGFloat = 294
        var limits: ClosedRange<CGFloat> = 0...294
        var growsLeft = false
        var resize: ((CGFloat, Bool) -> Void)?
        var collapse: (() -> Void)?
        private static let collapseDistance: CGFloat = 44
        private var startX: CGFloat = 0
        private var startWidth: CGFloat = 0

        override init(frame: NSRect) {
            super.init(frame: frame)
            setAccessibilityElement(true)
            setAccessibilityRole(.splitter)
        }

        required init?(coder: NSCoder) { nil }

        override func draw(_ dirtyRect: NSRect) {
            NSColor(theme.workspace.sidebar).setFill()
            bounds.fill()
            NSColor(theme.workspace.divider).setFill()
            NSRect(x: bounds.midX, y: 0, width: 1, height: bounds.height).fill()
            NSColor.secondaryLabelColor.setFill()
            let grip = min(24, bounds.height * 0.5)
            NSBezierPath(roundedRect: NSRect(x: bounds.midX - 1, y: bounds.midY - grip / 2, width: 2, height: grip),
                         xRadius: 1.5, yRadius: 1.5).fill()
        }

        override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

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
    case .added, .untracked: Color(red: 0.48, green: 0.83, blue: 0.65)
    case .deleted, .conflict: Color(red: 1, green: 0.55, blue: 0.59)
    case .modified, .typeChanged: Color(red: 0.98, green: 0.74, blue: 0.43)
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

private struct BranchBadges<Badge: View, Actions: View>: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let groups: [GraphReferenceBadge]
    let snapshot: RepositorySnapshot
    let tint: Color
    let promotion: GraphReferencePromotion
    @ViewBuilder let badge: (GraphReferenceBadge) -> Badge
    @ViewBuilder let actions: (RepositoryReference) -> Actions
    var body: some View {
        GeometryReader { geo in
            let layout = GraphReferenceLayout(groups, available: geo.size.width / zoom.scale,
                                              preferredID: promotion.badgeID, isCheckedOut: snapshot.isCheckedOut)
            HStack(spacing: 0) {
                HStack(spacing: zoom(4)) {
                    ForEach(layout.visible) { group in badge(group) }
                    if !layout.hidden.isEmpty { overflow(layout.hidden) }
                }
                .layoutPriority(1)
                Rectangle().fill(tint.opacity(0.20)).frame(height: 1)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .clipped()
        }
    }

    private func overflow(_ hidden: ArraySlice<GraphReferenceBadge>) -> some View {
        Menu {
            ForEach(hidden) { group in
                Menu(group.upstreamStatus ?? group.name) {
                    Button("Show Label in Graph") { promotion.badgeID = group.id }
                    Divider()
                    if group.references.count == 1 {
                        actions(group.reference)
                    } else {
                        ForEach(group.references) { ref in
                            Menu(ref.locationLabel + " · " + ref.name) { actions(ref) }
                        }
                    }
                }
            }
        } label: {
            Text("+\(hidden.count)").font(.system(size: zoom(10), weight: .semibold))
                .monospacedDigit()
                .padding(.horizontal, zoom(4))
                .padding(.vertical, zoom(2))
                .foregroundStyle(.secondary)
                .background(theme.workspace.selection.opacity(0.65), in: RoundedRectangle(cornerRadius: zoom(4)))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden)
        .fixedSize().layoutPriority(1)
        .accessibilityLabel("Show \(hidden.count) more labels")
        .help("Show other branches and tags at this commit")
    }

}

private struct SelectorStyle: ViewModifier {
    @Environment(\.appZoomLevel) private var zoom
    let caption: String
    let value: String

    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: zoom(1)) {
            Text(caption).font(.system(size: zoom(10), weight: .medium)).foregroundStyle(.secondary)
            content.menuStyle(.borderlessButton).font(zoom.font(.callout).weight(.semibold))
                .frame(maxWidth: zoom(150), alignment: .leading)
        }.accessibilityLabel(caption + ", " + value)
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
        .contextMenu {
            Button("Open Diff") { open(.stash(part), file) }
            FileLocationMenu(root: root, path: file.path)
        }
    }
}
