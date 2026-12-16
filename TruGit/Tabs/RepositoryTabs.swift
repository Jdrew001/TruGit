import SwiftUI

/// The visible control for a running Git operation, scoped to its repository tab.
enum RepositoryActivity: Equatable {
    case pull, push, actions
    case commit(amending: Bool, andPush: Bool), discard
    case stage(Set<String>?), unstage(Set<String>?)
    case resolve(String, workingCopy: Bool)
    case continueIntegration, skipIntegration, abortIntegration

    init(_ action: GitBranchAction) {
        switch action {
        case .pull: self = .pull
        case .push, .publish: self = .push
        case .worktree(.commit(let draft, _, let destination)):
            self = .commit(amending: draft.amendment != nil, andPush: destination != nil)
        case .worktree(.stage(let paths)): self = .stage(paths.map(Set.init))
        case .worktree(.unstage(let paths)): self = .unstage(paths.map(Set.init))
        case .worktree(.discardUnstaged): self = .discard
        case .resolve(let file, .workingCopy): self = .resolve(file.path, workingCopy: true)
        case .resolve(let file, _): self = .resolve(file.path, workingCopy: false)
        case .continueIntegration: self = .continueIntegration
        case .skipIntegration: self = .skipIntegration
        case .abortIntegration: self = .abortIntegration
        default: self = .actions
        }
    }
}

extension EnvironmentValues {
    @Entry var repositoryActivity: RepositoryActivity?
}

struct CommitJump: Equatable {
    let id = UUID()
    let commitID: String
    var preservesSelection = false
}

enum RepositorySelection: Hashable {
    case changes
    case history
    case pullRequests
    case reference(String)
}

struct SwitchStep {
    let from: String
    let head: String
    let to: String
    var action: GitBranchAction { .replaySwitch(from: from, expectedHead: head, to: to) }
}

@MainActor
@Observable
final class RepositoryTab: Identifiable {
    nonisolated let id: URL
    var snapshot: RepositorySnapshot {
        didSet {
            if oldValue.repository.integration != snapshot.repository.integration,
               snapshot.repository.integration != nil {
                showWorkInProgress()
            }
        }
    }
    var selection: RepositorySelection? = .history
    var pushingTo: String?
    var activity: RepositoryActivity?
    var switchUndo: SwitchStep?
    var switchRedo: SwitchStep?
    var referenceFilter = ""
    private let sidebarPreferencesKey: String
    var sidebarSections: [String: Bool] {
        didSet { UserDefaults.standard.set(sidebarSections, forKey: sidebarPreferencesKey) }
    }
    var historySelection: HistorySelection?
    var historyPageLimit = GitHistory.pageSize
    var worktreeFileCommit: String?
    var commitJump: CommitJump?
    var pendingPull: PullRequestLink?
    var commitDraft = CommitDraft()
    var pendingCommitBatch: CommitBatch?
    var diff: DiffSelection?

    private struct WorktreeDraft {
        let commit: CommitDraft
        let batch: CommitBatch?
        let undo: SwitchStep?
        let redo: SwitchStep?
    }

    private var worktreeDrafts: [URL: WorktreeDraft] = [:]

    var root: URL { snapshot.repository.root }
    var alias: String?
    var folderName: String { id.lastPathComponent.isEmpty ? id.path : id.lastPathComponent }
    var title: String { alias ?? folderName }

    init(snapshot: RepositorySnapshot, id: URL, alias: String? = nil) {
        self.alias = alias
        self.id = id
        self.snapshot = snapshot
        let key = "sidebarSections.v1." + id.path
        sidebarPreferencesKey = key
        let saved = UserDefaults.standard.dictionary(forKey: key) as? [String: Bool] ?? [:]
        sidebarSections = SidebarBranchRow.inheritRemoteExpansion(in: saved, badges: snapshot.sidebarReferences[.remote] ?? [])
        if sidebarSections != saved { UserDefaults.standard.set(sidebarSections, forKey: key) }
        if snapshot.repository.integration != nil { showWorkInProgress() }
    }

    func activateWorktree(_ destination: RepositorySnapshot) {
        if root != destination.repository.root {
            worktreeDrafts[root] = WorktreeDraft(commit: commitDraft, batch: pendingCommitBatch, undo: switchUndo, redo: switchRedo)
            let draft = worktreeDrafts.removeValue(forKey: destination.repository.root)
            commitDraft = draft?.commit ?? CommitDraft()
            pendingCommitBatch = draft?.batch
            switchUndo = draft?.undo
            switchRedo = draft?.redo
            selection = .history
            historySelection = nil
            historyPageLimit = GitHistory.pageSize
            worktreeFileCommit = nil
            commitJump = nil
            diff = nil
        }
        snapshot = destination
        if destination.repository.integration != nil { showWorkInProgress() }
    }

    func forgetWorktree(_ root: URL) {
        worktreeDrafts.removeValue(forKey: root)
    }

    func showWorkInProgress() {
        selection = .history
        historySelection = .workInProgress
        commitJump = nil
    }

    func selectReference(_ reference: RepositoryReference) {
        selection = .reference(reference.id)
        diff = nil
        historySelection = .commit(reference.commitID)
        commitJump = CommitJump(commitID: reference.commitID)
    }
}

enum GroupEditor: Identifiable {
    case create(RepositoryTab)
    case rename(RepositoryTabGroup)

    var id: String {
        switch self {
        case .create(let tab): tab.id.path
        case .rename(let group): group.id.uuidString
        }
    }

    var initialName: String {
        if case .rename(let group) = self { return group.name }
        return ""
    }

    func change(_ name: String) -> TabOrganizationChange {
        switch self {
        case .create(let tab): .create(tab.id.path, name: name)
        case .rename(let group): .rename(group.id, name)
        }
    }
}

private extension TabGroupColor {
    var tint: Color {
        switch self {
        case .cyan: .cyan
        case .purple: .purple
        case .mint: .mint
        case .pink: .pink
        case .blue: .blue
        case .orange: .orange
        }
    }

    var name: String { String(describing: self).capitalized }
}

struct WorkspaceBreadcrumb: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let repository: String
    let branch: String
    let group: String?
    let expanded: Bool
    let toggle: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: zoom(8)) {
                if let group {
                    HStack(spacing: zoom(6)) {
                        Image(systemName: "square.stack.3d.up")
                            .foregroundStyle(theme.workspace.accent)
                            .accessibilityHidden(true)
                        Text(group).foregroundStyle(.primary.opacity(0.80))
                            .lineLimit(1).frame(maxWidth: zoom(130))
                    }
                    .font(.system(size: zoom(11), weight: .medium))
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, zoom(6)).frame(height: zoom(21))
                    .background(theme.workspace.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: zoom(6)))
                }
                Text(repository).font(.system(size: zoom(13), weight: .semibold))
                    .lineLimit(1).truncationMode(.middle).frame(maxWidth: zoom(160))
                    .fixedSize(horizontal: true, vertical: false)
                Text("/").font(.system(size: zoom(12))).foregroundStyle(.tertiary)
                Text(branch).font(.system(size: zoom(12), design: .monospaced))
                    .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: zoom(156))
                    .fixedSize(horizontal: true, vertical: false)
                Image(systemName: "chevron.down").font(.system(size: zoom(9), weight: .medium))
                    .foregroundStyle(.secondary).rotationEffect(.degrees(expanded ? 180 : 0))
            }
            .padding(.horizontal, zoom(10)).frame(height: zoom(33))
            .background(theme.workspace.primary.opacity(expanded ? 0.11 : hovered ? 0.06 : 0),
                        in: RoundedRectangle(cornerRadius: zoom(8)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: expanded)
        .keyboardShortcut("p", modifiers: [.command, .option])
        .accessibilityIdentifier("workspace-breadcrumb")
        .accessibilityLabel([group, repository, branch].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
        .accessibilityHint("Switch repository or group")
        .help("Switch Repository (⌥⌘P)")
        .workspaceDropdownAnchor(.repositories)
    }
}

struct RepositoryTabs: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: RepositoryModel
    let editGroup: (GroupEditor) -> Void
    let editAlias: (RepositoryTab) -> Void

    var body: some View {
        let groups = model.tabGroups
        let memberships = Dictionary(uniqueKeysWithValues: groups.flatMap { group in group.members.map { ($0, group) } })
        let firstMembers = Dictionary(grouping: model.tabs, by: { memberships[$0.id.path]?.id })
            .compactMapValues { $0.first?.id }
        HStack(spacing: zoom(3)) {
            if model.tabs.count == 1, groups.isEmpty, let tab = model.tabs.first {
                repositoryTab(tab, group: nil)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        HStack(spacing: zoom(3)) {
                            ForEach(model.tabs) { tab in
                                let group = memberships[tab.id.path]
                                if let group, firstMembers[group.id] == tab.id {
                                    groupHeader(group).id(group.id)
                                }
                                if group?.collapsed != true {
                                    repositoryTab(tab, group: group).id(tab.id)
                                }
                            }
                        }.padding(.leading, zoom(2))
                    }
                    .scrollIndicators(.hidden)
                    .onChange(of: model.activeID, initial: true) {
                        guard let selected = model.activeID else { return }
                        if let group = memberships[selected.path], group.collapsed { proxy.scrollTo(group.id, anchor: .leading) }
                        else { proxy.scrollTo(selected, anchor: .leading) }
                    }
                }
            }
            addRepositoryButton
        }
    }

    private func groupHeader(_ group: RepositoryTabGroup) -> some View {
        let active = group.collapsed && model.activeID.map { group.members.contains($0.path) } == true
        return Button { model.organizeTabs(.toggle(group.id)) } label: {
            HStack(spacing: zoom(5)) {
                Image(systemName: "circle.fill").font(.system(size: zoom(6)))
                Text(group.name).lineLimit(1).truncationMode(.tail)
                if group.collapsed { Text(group.members.count, format: .number).monospacedDigit() }
            }
            .font(zoom.font(.caption).weight(.semibold)).foregroundStyle(group.color.tint)
            .padding(.horizontal, zoom(7)).frame(height: zoom(22))
            .background(group.color.tint.opacity(active ? 0.20 : 0.10), in: RoundedRectangle(cornerRadius: zoom(6)))
            .padding(.horizontal, zoom(4)).frame(maxWidth: zoom(185), minHeight: zoom(34))
            .fixedSize(horizontal: true, vertical: false).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(group.name)
        .accessibilityValue(group.collapsed ? "Collapsed" : "Expanded")
        .help((group.collapsed ? "Expand " : "Collapse ") + group.name + " · Drag to move group")
        .appContextMenu {
            AppMenuItem.submenu("Group Color", systemImage: "paintpalette") {
                for color in TabGroupColor.allCases {
                    AppMenuItem(color.name, systemImage: "circle.fill", tint: color.tint,
                                isSelected: color == group.color) {
                        model.organizeTabs(.setColor(group.id, color))
                    }
                }
            }
            AppMenuItem.divider
            AppMenuItem("Rename Group…", systemImage: "pencil") { editGroup(.rename(group)) }
            AppMenuItem("Ungroup Tabs", systemImage: "rectangle.3.offgrid") { model.organizeTabs(.ungroup(group.id)) }
        }
        .overlay { RepositoryTabDrag(target: .group(group.id), model: model).accessibilityHidden(true) }
    }

    private var addRepositoryButton: some View {
        HStack(spacing: 0) {
            Button(action: model.openRepository) {
                Image(systemName: "plus")
                    .frame(width: zoom(28), height: zoom(34)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add repository")
            .help("Open or initialize one or more repositories (⌘O)")

            AppMenu {
                AppMenuItem("Add Local Repositories…", systemImage: "folder.badge.plus", action: model.openRepository)
                AppMenuItem("Clone Repository…", systemImage: "arrow.down.doc", action: model.showCloneSheet)
            } label: {
                Image(systemName: "chevron.down").font(zoom.font(.caption2))
                    .frame(width: zoom(18), height: zoom(34)).contentShape(Rectangle())
            }
            .fixedSize()
            .accessibilityLabel("Repository options").help("Repository options")
        }
        .disabled(model.isLoading)
        .overlay { RepositoryTabDrag(target: .end, model: model).accessibilityHidden(true) }
    }

    private func repositoryTab(_ tab: RepositoryTab, group: RepositoryTabGroup?) -> some View {
        let isSelected = tab.id == model.activeID
        return HStack(spacing: zoom(5)) {
            Button { model.selectTab(tab.id) } label: {
                Label(tab.title, systemImage: tab.root == tab.id ? "folder" : "externaldrive")
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.leading, zoom(8))
                    .frame(maxWidth: zoom(155), minHeight: zoom(28), alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .help(tab.root.path)

            Button { model.closeTab(tab.id) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: zoom(8), weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: zoom(22), height: zoom(25)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close \(tab.title)").help("Close tab")
        }
        .fixedSize(horizontal: true, vertical: false)
        .font(.system(size: zoom(13), weight: isSelected ? .semibold : .medium))
        .foregroundStyle(isSelected ? .primary : .secondary)
        .background(isSelected ? theme.workspace.selection : .clear, in: RoundedRectangle(cornerRadius: zoom(7)))
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: isSelected)
        .appContextMenu {
            repositoryTabMenu(tab: tab, model: model, editGroup: editGroup, editAlias: editAlias)
        }
        .accessibilityAction(named: "Edit Tab Alias") { editAlias(tab) }
        .overlay { RepositoryTabDrag(target: .tab(tab), model: model).accessibilityHidden(true) }
    }
}

@MainActor @AppMenuBuilder
func repositoryTabMenu(tab: RepositoryTab, model: RepositoryModel,
                       editGroup: @escaping (GroupEditor) -> Void, editAlias: @escaping (RepositoryTab) -> Void,
                       includesClose: Bool = false) -> [AppMenuItem] {
    let group = model.tabGroups.first { $0.members.contains(tab.id.path) }
    AppMenuItem.submenu("Move Tab to Group", systemImage: "folder") {
        AppMenuItem("New Group…", systemImage: "folder.badge.plus") { editGroup(.create(tab)) }
        for destination in model.tabGroups where destination.id != group?.id {
            AppMenuItem(destination.name, systemImage: "circle.fill", tint: destination.color.tint) {
                model.organizeTabs(.move(tab.id.path, .group(destination.id)))
            }
        }
    }
    if group != nil {
        AppMenuItem("Remove from Group", systemImage: "folder.badge.minus") { model.organizeTabs(.removeFromGroup(tab.id.path)) }
    }
    AppMenuItem.divider
    AppMenuItem("Edit Tab Alias…", systemImage: "pencil") { editAlias(tab) }
    if tab.alias != nil {
        AppMenuItem("Remove Alias", systemImage: "eraser") { model.setAlias("", for: tab) }
    }
    if includesClose {
        AppMenuItem("Close Repository Tab", systemImage: "xmark", role: .destructive) { model.closeTab(tab.id) }
    }
}

struct RepositorySwitcher: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: RepositoryModel
    let select: (RepositoryTab) -> Void
    let add: (UUID?) -> Void
    let editGroup: (GroupEditor) -> Void
    let editAlias: (RepositoryTab) -> Void
    @State private var managingTabs = false
    @AppStorage("pinnedRepositoryGroups") private var savedPins = ""
    @State private var query = ""
    @State private var inspectedID: UUID?
    @FocusState private var searching: Bool

    private struct Section: Identifiable {
        let id: UUID?
        let name: String
        let color: Color
        let tabs: [RepositoryTab]
    }

    private var sections: [Section] {
        let groups = model.tabGroups
        let grouped = Set(groups.flatMap(\.members))
        let ungrouped = model.tabs.filter { !grouped.contains($0.id.path) }
        let sections = groups.map { group in
            Section(id: group.id, name: group.name, color: group.color.tint,
                    tabs: model.tabs.filter { group.members.contains($0.id.path) })
        }
        if ungrouped.isEmpty, !sections.isEmpty { return sections }
        return sections + [Section(id: nil, name: "Ungrouped", color: .secondary, tabs: ungrouped)]
    }

    private var pinned: Set<String> { Set(savedPins.split(separator: ",").map(String.init)) }

    var body: some View {
        let groups = sections
        let selected = groups.first { $0.id == inspectedID } ?? groups.first
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = search(term, in: groups)
        VStack(alignment: .leading, spacing: 0) {
            searchField(groupCount: model.tabGroups.count, firstResult: results.first?.tab)
            divider
            if term.isEmpty, let selected {
                HStack(spacing: 0) {
                    groupsRail(groups, selected: selected.id)
                        .frame(width: zoom(184))
                    theme.workspace.divider.frame(width: 1)
                    repositoryList(selected)
                }
                .frame(height: zoom(288))
            } else {
                searchResults(results)
            }
            if managingTabs {
                divider
                RepositoryTabs(model: model, editGroup: editGroup, editAlias: editAlias)
                    .padding(.horizontal, zoom(7)).padding(.vertical, zoom(4))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("repository-tabs-manager")
            }
            divider
            HStack(spacing: zoom(10)) {
                if let active = model.activeTab {
                    Button("New Group…", systemImage: "plus") { editGroup(.create(active)) }
                        .buttonStyle(.plain)
                        .foregroundStyle(theme.workspace.accent)
                }
                Spacer(minLength: zoom(4))
                if term.isEmpty && !model.tabGroups.isEmpty {
                    Text("Click group to browse · Pin favorites")
                        .font(.system(size: zoom(10), design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                let managerLabel = managingTabs ? "Hide Tabs" : "Manage Tabs"
                Button {
                    withAnimation(WorkspaceMotion.panel(reduceMotion: reduceMotion)) { managingTabs.toggle() }
                } label: {
                    Image(systemName: "rectangle.on.rectangle")
                        .foregroundStyle(managingTabs ? theme.workspace.accent : .secondary)
                        .frame(width: zoom(24), height: zoom(24))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(managerLabel)
                .help(managerLabel)
            }
            .font(.system(size: zoom(11), weight: .medium))
            .padding(.horizontal, zoom(12)).frame(height: zoom(33))
            .background(theme.workspace.card)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("repository-switcher")
        .defaultFocus($searching, true)
        .onAppear {
            inspectedID = groups.first { section in section.tabs.contains { $0.id == model.activeID } }?.id
        }
        .task {
            try? await Task.sleep(for: .milliseconds(80))
            if !Task.isCancelled { searching = true }
        }
    }

    private var divider: some View { theme.workspace.divider.frame(height: 1) }

    private func searchField(groupCount: Int, firstResult: RepositoryTab?) -> some View {
        let repositoryCount = model.tabs.count
        let prompt = groupCount > 0
            ? "Filter \(groupCount) \(groupCount == 1 ? "group" : "groups") or \(repositoryCount) \(repositoryCount == 1 ? "repository" : "repositories")…"
            : "Filter repositories…"
        return HStack(spacing: zoom(8)) {
            Image(systemName: "magnifyingglass").foregroundStyle(.tertiary).accessibilityHidden(true)
            TextField("Filter groups or repositories", text: $query, prompt: Text(prompt).foregroundStyle(.tertiary))
                .textFieldStyle(.plain).focused($searching)
                .accessibilityIdentifier("repository-switcher-search")
                .onSubmit { if let firstResult { select(firstResult) } }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).accessibilityLabel("Clear repository search")
            }
        }
        .font(.system(size: zoom(12.5)))
        .padding(.horizontal, zoom(15)).frame(height: zoom(39))
        .background(theme.workspace.card)
    }

    private func groupsRail(_ groups: [Section], selected: UUID?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: zoom(13)) {
                let favorite = groups.filter(isPinned)
                if !favorite.isEmpty { groupRows("Pinned", groups: favorite, selected: selected) }
                let otherGroups = groups.filter { !isPinned($0) }
                if !otherGroups.isEmpty {
                    groupRows(model.tabGroups.isEmpty ? "Repositories" : "All Groups (\(model.tabGroups.count))",
                              groups: otherGroups, selected: selected)
                }
            }.padding(.horizontal, zoom(8)).padding(.vertical, zoom(12))
        }
        .background(theme.workspace.input)
    }

    private func groupRows(_ heading: String, groups: [Section], selected: UUID?) -> some View {
        VStack(alignment: .leading, spacing: zoom(2)) {
            sectionLabel(heading).padding(.horizontal, zoom(8)).padding(.bottom, zoom(2))
            ForEach(groups) { group in
                Button {
                    withAnimation(WorkspaceMotion.selection(reduceMotion: reduceMotion)) { inspectedID = group.id }
                } label: {
                    HStack(spacing: zoom(8)) {
                        Circle().fill(group.color).frame(width: zoom(6), height: zoom(6)).accessibilityHidden(true)
                        Text(group.name).lineLimit(1)
                        Spacer(minLength: zoom(4))
                        Text(group.tabs.count.formatted()).font(.system(size: zoom(10), design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(SwitcherRowStyle(active: group.id == selected))
                .accessibilityAddTraits(group.id == selected ? .isSelected : [])
            }
        }
    }

    private func repositoryList(_ group: Section) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                sectionLabel(group.name)
                Spacer()
                if let id = group.id {
                    let isPinned = pinned.contains(id.uuidString)
                    Button(isPinned ? "Pinned" : "Pin", systemImage: "pin") { togglePin(id) }
                        .buttonStyle(.plain)
                        .font(.system(size: zoom(10.5), weight: .medium))
                        .foregroundStyle(isPinned ? theme.workspace.accent : .secondary)
                        .padding(.horizontal, zoom(5)).padding(.vertical, zoom(3))
                        .background(isPinned ? theme.workspace.accent.opacity(0.14) : .clear,
                                    in: RoundedRectangle(cornerRadius: zoom(4)))
                        .accessibilityLabel(isPinned ? "Unpin group" : "Pin group")
                }
            }
            .padding(.horizontal, zoom(16)).frame(height: zoom(38))
            ScrollView {
                LazyVStack(spacing: zoom(2)) {
                    ForEach(group.tabs) { repositoryRow($0) }
                }.padding(.horizontal, zoom(8))
            }
            Button {
                add(group.id)
            } label: {
                Label(group.id == nil ? "Add Repository…" : "Add Repo to \(group.name)…", systemImage: "plus")
                    .lineLimit(1)
                    .padding(.horizontal, zoom(12)).frame(height: zoom(32))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .font(.system(size: zoom(11.5), weight: .medium))
            .foregroundStyle(.secondary)
            .disabled(model.isLoading)
            .background(alignment: .top) {
                UnevenRoundedRectangle(topLeadingRadius: zoom(8), topTrailingRadius: zoom(8))
                    .strokeBorder(theme.workspace.divider)
                    .mask(alignment: .top) { Rectangle().frame(height: zoom(8)) }
            }
            .padding(zoom(8))
        }
    }

    private func search(_ term: String, in groups: [Section]) -> [(tab: RepositoryTab, group: String)] {
        groups.flatMap { group in
            group.tabs.filter { tab in
                term.isEmpty || group.name.localizedStandardContains(term)
                    || tab.title.localizedStandardContains(term) || tab.root.path.localizedStandardContains(term)
                    || tab.snapshot.repository.branch.localizedStandardContains(term)
            }.map { ($0, group.name) }
        }
    }

    private func searchResults(_ results: [(tab: RepositoryTab, group: String)]) -> some View {
        ScrollView {
            if results.isEmpty {
                Text("No matching repositories")
                    .font(.system(size: zoom(12.5))).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: zoom(66))
            } else {
                LazyVStack(spacing: zoom(2)) {
                    ForEach(results, id: \.tab.id) { result in repositoryRow(result.tab, groupName: result.group) }
                }
                .padding(zoom(8))
            }
        }.frame(height: zoom(min(300, max(66, CGFloat(results.count) * 31 + 16))))
    }

    private func repositoryRow(_ repository: RepositoryTab, groupName: String? = nil) -> some View {
        let active = model.activeID == repository.id
        return Button { select(repository) } label: {
            HStack(spacing: zoom(8)) {
                Image(systemName: "arrow.triangle.branch")
                    .foregroundStyle(active ? .primary : .tertiary)
                    .accessibilityHidden(true)
                Text(repository.title).lineLimit(1)
                Spacer(minLength: zoom(4))
                if let groupName {
                    Text(groupName).font(.system(size: zoom(11))).lineLimit(1)
                        .padding(.horizontal, zoom(6)).padding(.vertical, zoom(2))
                        .background(theme.workspace.primary.opacity(active ? 0.18 : 0.06), in: RoundedRectangle(cornerRadius: zoom(4)))
                }
                if active { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
        }
        .buttonStyle(SwitcherRowStyle(active: active, repository: true))
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(repository.root.path)
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title.uppercased()).font(.system(size: zoom(10.5), weight: .semibold))
            .tracking(zoom(0.65)).foregroundStyle(.tertiary).lineLimit(1)
    }

    private func isPinned(_ group: Section) -> Bool {
        group.id.map { pinned.contains($0.uuidString) } ?? false
    }

    private func togglePin(_ id: UUID) {
        var next = pinned
        if next.remove(id.uuidString) == nil { next.insert(id.uuidString) }
        withAnimation(WorkspaceMotion.selection(reduceMotion: reduceMotion)) {
            savedPins = next.sorted().joined(separator: ",")
        }
    }
}

private struct SwitcherRowStyle: ButtonStyle {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @State private var hovering = false
    let active: Bool
    var repository = false

    private var fill: Color {
        if active && repository { return theme.workspace.commitButton }
        return theme.workspace.primary.opacity(active ? 0.11 : hovering ? 0.06 : 0)
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(foreground)
            .font(.system(size: zoom(repository ? 12.5 : 12), weight: active ? .medium : .regular))
            .padding(.horizontal, zoom(repository ? 11 : 8))
            .frame(height: zoom(repository ? 31 : 30))
            .background(fill, in: RoundedRectangle(cornerRadius: zoom(8)))
            .opacity(configuration.isPressed ? 0.78 : 1)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }

    private var foreground: Color {
        if active && repository { return theme.workspace.commitButtonLabel }
        return theme.workspace.primary.opacity(active || hovering ? 1 : repository ? 0.80 : 0.70)
    }
}

struct GroupNameEditor: View {
    let editor: GroupEditor
    let save: (String) -> Void
    @State private var name: String

    init(editor: GroupEditor, save: @escaping (String) -> Void) {
        self.editor = editor
        self.save = save
        _name = State(initialValue: editor.initialName)
    }

    var body: some View {
        WorkspaceNameDialog(title: editor.initialName.isEmpty ? "New Tab Group" : "Rename Tab Group",
                            field: "Group name", name: $name, submitTitle: "Save",
                            canSubmit: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
            save(name)
        }
    }
}

struct TabAliasEditor: View {
    let tab: RepositoryTab
    let save: (String) -> Void
    @State private var name: String

    init(tab: RepositoryTab, save: @escaping (String) -> Void) {
        self.tab = tab
        self.save = save
        _name = State(initialValue: tab.alias ?? "")
    }

    var body: some View {
        WorkspaceNameDialog(title: "Edit Tab Alias", message: tab.id.path, field: "Tab alias",
                            placeholder: tab.folderName, name: $name, submitTitle: "Save") {
            save(name)
        }
    }
}
