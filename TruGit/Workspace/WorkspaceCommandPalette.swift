import SwiftUI

struct WorkspaceCommand: Identifiable {
    let id: String
    let title: String
    let icon: String
    let enabled: Bool
    let trailingText: String?
    let detail: String?
    let keywords: String
    let dismissOnRun: Bool
    let run: () -> Void

    init(_ title: String, icon: String, enabled: Bool = true, id: String? = nil, trailingText: String? = nil,
         detail: String? = nil, keywords: String = "", dismissOnRun: Bool = true,
         run: @escaping () -> Void) {
        self.id = id ?? title
        self.title = title
        self.icon = icon
        self.enabled = enabled
        self.trailingText = trailingText
        self.detail = detail
        self.keywords = keywords
        self.dismissOnRun = dismissOnRun
        self.run = run
    }
}

struct WorkspaceCommandPalette: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let root: URL
    let commands: [WorkspaceCommand]
    let repositoryCommands: [WorkspaceCommand]
    let references: [RepositoryReference]
    let openCommit: (GitCommit) -> Void
    let openReference: (RepositoryReference) -> Void
    let openPull: (PullRequestLink) -> Void
    let dismiss: () -> Void

    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var enteringPullLink = false
    @State private var highlighted: String?
    @State private var matchingCommits: [GitCommit] = []
    @State private var loadedQuery = ""
    @State private var searchError: String?

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func exactMatch(_ command: WorkspaceCommand) -> Bool {
        term.localizedCaseInsensitiveCompare(command.title) == .orderedSame ||
        term.localizedCaseInsensitiveCompare("git " + command.title) == .orderedSame
    }

    private var goToPull: WorkspaceCommand {
        WorkspaceCommand("Go to PR", icon: "link", detail: "Paste a GitHub link",
                         keywords: "goto open pull request URL", dismissOnRun: false) {
            enteringPullLink = true
            query = ""
            searchFocused = true
        }
    }

    private func select(_ command: WorkspaceCommand) {
        guard command.enabled else { return }
        if command.dismissOnRun { dismiss() }
        command.run()
    }

    private var isLinkSearch: Bool {
        enteringPullLink || (term.contains("://") && term.contains("/pull/"))
    }

    private var matches: [WorkspaceCommand] {
        if isLinkSearch {
            guard let link = PullRequestLink(term) else { return [] }
            return [WorkspaceCommand("Go to PR", icon: "arrow.triangle.pull",
                                     detail: "\(link.repository.id) #\(link.number)") { openPull(link) }]
        }
        let available = commands + [goToPull]
        guard !term.isEmpty else { return available }
        let words = term.split(whereSeparator: \.isWhitespace)
        func matchesWords(in text: String) -> Bool {
            words.allSatisfy { text.localizedStandardContains($0) }
        }
        var matchingTitles: [WorkspaceCommand] = []
        var matchingKeywords: [WorkspaceCommand] = []
        for command in available {
            if exactMatch(command) {
                matchingTitles.insert(command, at: 0)
            } else if matchesWords(in: command.title) {
                matchingTitles.append(command)
            } else if matchesWords(in: command.title + " " + command.keywords) {
                matchingKeywords.append(command)
            }
        }
        let repositories = repositoryCommands.lazy.filter { matchesWords(in: $0.title + " " + $0.keywords) }.prefix(10)
        let refs = references.lazy.filter { $0.name.localizedStandardContains(term) }.prefix(10)
        let refResults = refs.map { ref in
            WorkspaceCommand(ref.name, icon: ref.kind.icon, id: "ref/" + ref.id,
                             trailingText: ref.kind.label) { openReference(ref) }
        }
        let commitResults = (loadedQuery == term ? matchingCommits : []).map { commit in
            WorkspaceCommand(commit.subject, icon: "circle.circle", id: "commit/" + commit.id,
                             trailingText: commit.shortID) { openCommit(commit) }
        }
        return matchingTitles + matchingKeywords + repositories + refResults + commitResults
    }

    private func activeCommand(in results: [WorkspaceCommand]) -> WorkspaceCommand? {
        if let highlighted, let selected = results.first(where: { $0.enabled && $0.id == highlighted }) {
            return selected
        }
        // Return on a disabled "Pull" must not open Pull Requests or a similarly named ref.
        if let first = results.first, !first.enabled, exactMatch(first) { return nil }
        return results.first(where: \.enabled)
    }

    var body: some View {
        let results = matches
        let active = activeCommand(in: results)
        let shape = RoundedRectangle(cornerRadius: zoom(15))
        VStack(spacing: 0) {
            HStack(spacing: zoom(12)) {
                Image(systemName: isLinkSearch ? "link" : "magnifyingglass").font(.system(size: zoom(15), weight: .medium))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
                TextField(enteringPullLink ? "Paste a GitHub pull request link…" : "Search commands, repos, branches, commits, or paste a PR link…", text: $query)
                    .font(.system(size: zoom(14)))
                    .textFieldStyle(.plain).focused($searchFocused)
                    .accessibilityIdentifier("workspace-command-search")
                    .onSubmit { if let active { select(active) } }
                Button(action: dismiss) {
                    Text("ESC").font(.system(size: zoom(10), design: .monospaced))
                        .foregroundStyle(.secondary).padding(.horizontal, zoom(5)).padding(.vertical, zoom(3))
                        .background(theme.workspace.segmentActive, in: RoundedRectangle(cornerRadius: zoom(4)))
                }
                .buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("Close Command Palette")
            }
            .padding(.horizontal, zoom(16)).frame(height: zoom(49))
            theme.workspace.divider.frame(height: 1)
            if results.isEmpty {
                Text(emptyMessage)
                    .font(.system(size: zoom(12.5))).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: zoom(64))
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: zoom(2)) {
                            ForEach(results) { command in commandRow(command, active: command.id == active?.id) }
                        }.padding(zoom(8))
                    }
                    .frame(height: zoom(min(320, CGFloat(results.count) * 33 + 16)))
                    .onChange(of: active?.id) { _, id in
                        if let id { proxy.scrollTo(id) }
                    }
                }
            }
        }
        .frame(width: zoom(512))
        .background {
            shape.fill(reduceTransparency ? theme.workspace.panel : theme.workspace.elevated)
                .background(.regularMaterial, in: shape)
                .shadow(color: .black.opacity(0.7), radius: zoom(30), y: zoom(22))
        }
        .overlay { shape.strokeBorder(theme.workspace.divider).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Command Palette")
        .defaultFocus($searchFocused, true)
        .task {
            try? await Task.sleep(for: .milliseconds(80))
            if !Task.isCancelled { searchFocused = true }
        }
        .onChange(of: query) { highlighted = nil }
        .task(id: term) { await searchCommits(term) }
        .onKeyPress(.upArrow) { moveHighlight(in: results, from: active, by: -1) }
        .onKeyPress(.downArrow) { moveHighlight(in: results, from: active, by: 1) }
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: active?.id)
    }

    private func commandRow(_ command: WorkspaceCommand, active: Bool) -> some View {
        Button { select(command) } label: {
            HStack(spacing: zoom(10)) {
                Image(systemName: command.icon).frame(width: zoom(16)).foregroundStyle(.secondary).accessibilityHidden(true)
                Text(command.title).lineLimit(1).layoutPriority(1)
                if let detail = command.detail {
                    Text(detail)
                        .font(.system(size: zoom(11)))
                        .foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                        .help(detail)
                }
                Spacer(minLength: zoom(5))
                if let trailing = command.trailingText {
                    Text(trailing).font(.system(size: zoom(10.5), design: .monospaced)).foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if active {
                    Image(systemName: "return").foregroundStyle(.secondary).accessibilityHidden(true)
                }
            }
            .font(.system(size: zoom(12.5)))
            .padding(.horizontal, zoom(12)).frame(height: zoom(31))
            .background(active ? theme.workspace.selection : .clear, in: RoundedRectangle(cornerRadius: zoom(9)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(active ? .defaultAction : nil)
        .disabled(!command.enabled).opacity(command.enabled ? 1 : 0.42)
        .accessibilityLabel(command.title)
        .accessibilityValue(command.detail ?? command.trailingText ?? "")
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var emptyMessage: String {
        if isLinkSearch {
            return term.isEmpty ? "https://github.com/owner/repo/pull/123" : "Enter a link to a pull request on github.com."
        }
        return searchError ?? (loadedQuery == term ? "No matching results" : "Searching commits…")
    }

    private func searchCommits(_ term: String) async {
        searchError = nil
        guard !term.isEmpty, !isLinkSearch else {
            loadedQuery = ""
            matchingCommits = []
            return
        }
        do {
            try await Task.sleep(for: .milliseconds(150))
            let commits = try await GitHistory.commits(in: root, maximum: 10, query: term)
            try Task.checkCancellation()
            matchingCommits = commits
            loadedQuery = term
        } catch {
            guard !Task.isCancelled else { return }
            matchingCommits = []
            loadedQuery = term
            searchError = error.localizedDescription
        }
    }

    private func moveHighlight(in results: [WorkspaceCommand], from active: WorkspaceCommand?, by step: Int) -> KeyPress.Result {
        let enabled = results.filter(\.enabled)
        if active == nil, let first = enabled.first {
            highlighted = first.id
            return .handled
        }
        guard let index = enabled.firstIndex(where: { $0.id == active?.id }) else { return .ignored }
        highlighted = enabled[min(enabled.count - 1, max(0, index + step))].id
        return .handled
    }
}

struct RepositoryActionsDropdown: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let commands: [WorkspaceCommand]
    let sensitive: [WorkspaceCommand]
    let select: (WorkspaceCommand) -> Void

    @State private var expanded: CommandGroup?

    private static let rowSpacing: CGFloat = 2
    private static let menuPadding: CGFloat = 6
    private static let flyoutWidth: CGFloat = 224

    private enum CommandGroup: Int, CaseIterable {
        case branch, commit

        var title: String { self == .branch ? "Branch Actions…" : "Commit Actions…" }
        var icon: String { self == .branch ? "arrow.triangle.branch" : "point.topleft.down.to.point.bottomright.curvepath" }

        var commandIDs: [String] {
            switch self {
            case .branch:
                ["New Branch…", "Merge Branches…", "Branch Actions…", "Undo", "Redo"]
            case .commit:
                ["Stash", "Pop Latest Stash"]
            }
        }
    }

    var body: some View {
        let nestedIDs = Set(CommandGroup.allCases.flatMap(\.commandIDs))
        let utilities = Set(["Open in Terminal", "Reveal Repository in Finder", "Copy Repository Path", "Filter References"])
        VStack(spacing: zoom(Self.rowSpacing)) {
            ForEach(CommandGroup.allCases, id: \.self) { group in
                disclosure(group)
            }
            ActionsDropdownDivider()
            if !sensitive.isEmpty {
                ForEach(sensitive) { command in action(command, sensitive: true) }
                ActionsDropdownDivider()
            }
            ForEach(commands.filter { !nestedIDs.contains($0.id) && !utilities.contains($0.id) }) {
                action($0)
            }
            ActionsDropdownDivider()
            ForEach(commands.filter { utilities.contains($0.id) }) { action($0) }
        }
        .padding(zoom(Self.menuPadding))
        .overlay(alignment: .topLeading) {
            if let expanded {
                let rowOffset = CGFloat(expanded.rawValue) * (ActionsDropdownRow.height + Self.rowSpacing)
                flyout(expanded)
                    .offset(x: -zoom(Self.flyoutWidth), y: zoom(Self.menuPadding + rowOffset))
                    .transition(.opacity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Repository Actions")
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: expanded)
    }

    private func disclosure(_ group: CommandGroup) -> some View {
        let open = expanded == group
        return ActionsDropdownRow(title: group.title, icon: group.icon, accessory: .disclosure, selected: open) {
            expanded = group
        }
        .accessibilityValue(open ? "Expanded" : "Collapsed")
        .onHover { inside in if inside { expanded = group } }
    }

    private func flyout(_ group: CommandGroup) -> some View {
        let shape = RoundedRectangle(cornerRadius: zoom(11))
        let children = group.commandIDs.compactMap { id in commands.first { $0.id == id } }
        return VStack(spacing: zoom(2)) {
            ForEach(children) { command in
                action(command, isNested: true)
            }
        }
        .padding(zoom(6))
        .frame(width: zoom(Self.flyoutWidth))
        .background {
            ZStack {
                if !reduceTransparency { shape.fill(.regularMaterial) }
                shape.fill(reduceTransparency ? theme.workspace.panel : theme.workspace.elevated)
            }
            .shadow(color: .black.opacity(0.58), radius: zoom(19), y: zoom(13))
        }
        .overlay { shape.strokeBorder(theme.workspace.divider).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(group.title)
    }

    private func action(_ command: WorkspaceCommand, sensitive: Bool = false, isNested: Bool = false) -> some View {
        let title = command.id == "Branch Actions…" ? "More Branch Actions…" : command.title
        return ActionsDropdownRow(title: title, icon: command.icon, accessory: shortcut(for: command),
                                  tint: sensitive ? (command.id == "Force Push with Lease…" ? theme.pull.amber : theme.patch.deletion) : nil) {
            select(command)
        }
        .disabled(!command.enabled)
        .onHover { inside in
            if inside && !isNested { expanded = nil }
        }
    }

    private func shortcut(for command: WorkspaceCommand) -> ActionsDropdownRow.Accessory? {
        switch command.id {
        case "Refresh Repository": .shortcut("⌘R")
        case "Filter References": .shortcut("⌘F")
        case "Resolve Merge Conflicts…": .shortcut("⌥⌘M")
        default: nil
        }
    }
}

struct ActionsDropdownDivider: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.appZoomLevel) private var zoom
    var body: some View {
        Rectangle()
            .fill(theme.workspace.subtle)
            .frame(height: 1)
            .padding(.horizontal, zoom(5))
            .padding(.vertical, zoom(3))
            .accessibilityHidden(true)
    }
}

struct ActionsDropdownRow: View {
    static let height: CGFloat = 29

    enum Accessory {
        case disclosure
        case shortcut(String)
    }

    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    let title: String
    let icon: String
    var accessory: Accessory?
    var selected = false
    var tint: Color?
    let perform: () -> Void

    @State private var hovering = false

    var body: some View {
        let active = enabled && (selected || hovering)
        let foreground = active && tint == nil
            ? theme.workspace.commitButtonLabel
            : tint ?? Color.primary.opacity(0.88)
        return Button(action: perform) {
            HStack(spacing: zoom(9)) {
                Image(systemName: icon)
                    .font(.system(size: zoom(13), weight: .medium))
                    .foregroundStyle(tint ?? (active ? foreground : .secondary))
                    .frame(width: zoom(17))
                    .accessibilityHidden(true)
                Text(title).font(.system(size: zoom(12.5)))
                    .lineLimit(1)
                Spacer(minLength: zoom(4))
                accessoryLabel
                    .foregroundStyle(active ? foreground.opacity(0.8) : .secondary)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, zoom(8))
            .frame(minHeight: zoom(Self.height))
            .background(active ? (tint?.opacity(0.16) ?? theme.workspace.commitButton) : .clear,
                        in: RoundedRectangle(cornerRadius: zoom(6)))
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: hovering)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private var accessoryLabel: some View {
        switch accessory {
        case .disclosure:
            Image(systemName: "chevron.right")
                .font(.system(size: zoom(9), weight: .semibold))
        case .shortcut(let text):
            Text(text).font(zoom.font(.caption2).monospaced())
        case nil:
            EmptyView()
        }
    }
}
