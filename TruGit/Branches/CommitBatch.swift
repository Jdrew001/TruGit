import SwiftUI

@Observable
final class CommitBatch: Identifiable {
    let id = UUID()
    let operation: CommitBatchOperation
    var commits: [GitCommit]
    var target: RevisionPoint
    let localBranches: [RevisionPoint]
    var mainline: Int
    var squash = false
    var customMessage: String?
    var removals: [(commit: GitCommit, index: Int)] = []

    init(operation: CommitBatchOperation = .cherryPick, commits: [GitCommit], target: RevisionPoint, localBranches: [RevisionPoint], mainline: Int = 1) {
        self.operation = operation
        self.commits = operation.ordered(commits)
        self.target = target
        self.localBranches = localBranches
        self.mainline = mainline
    }

    var hasMerge: Bool { commits.contains { $0.parents.count > 1 } }
    // Git uses a shared mainline for the entire sequence.
    var commonParentCount: Int { commits.map { max(1, $0.parents.count) }.min() ?? 1 }
    var message: String { customMessage ?? commits.first?.subject ?? "" }
    var countLabel: String { commits.count == 1 ? "1 commit" : "\(commits.count) commits" }

    func newCommits(in selection: [GitCommit]) -> [GitCommit] {
        var seen = Set(commits.map(\.id))
        return operation.ordered(selection.filter { seen.insert($0.id).inserted })
    }

    func append(_ selection: [GitCommit]) {
        let additions = newCommits(in: selection)
        let ids = Set(additions.map(\.id))
        commits.append(contentsOf: additions)
        removals.removeAll { ids.contains($0.commit.id) }
        mainline = min(mainline, commonParentCount)
    }

    func remove(_ commit: GitCommit) {
        guard let index = commits.firstIndex(where: { $0.id == commit.id }) else { return }
        removals.append((commits.remove(at: index), index))
    }

    func undoRemoval() {
        guard let last = removals.popLast() else { return }
        commits.insert(last.commit, at: min(last.index, commits.count))
        mainline = min(mainline, commonParentCount)
    }
}

struct CommitBatchSheet: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Bindable var batch: CommitBatch
    let otherWorktree: (String) -> GitWorktree?
    let addFromGraph: (CommitBatch) -> Void
    let run: (RevisionAction) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: zoom(10)) {
                Image(systemName: batch.operation.revisionOperation.icon)
                    .font(.system(size: zoom(16), weight: .semibold))
                    .foregroundStyle(theme.workspace.accent)
                    .frame(width: zoom(34), height: zoom(34))
                    .background(theme.workspace.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: zoom(8)))
                Text(batch.operation.rawValue + " commits").font(zoom.font(.title3).weight(.semibold))
                Spacer()
            }
            .padding(.horizontal, zoom(18)).padding(.vertical, zoom(13))
            Divider()
            VStack(alignment: .leading, spacing: zoom(15)) {
                HStack {
                    Text("Onto branch").font(zoom.font(.callout).weight(.medium))
                    Spacer()
                    Picker("Destination branch", selection: $batch.target) {
                        ForEach(batch.localBranches) { point in
                            Label(point.name, systemImage: "arrow.triangle.branch").tag(point)
                        }
                    }
                    .labelsHidden().fixedSize().frame(maxWidth: zoom(330), alignment: .trailing).clipped()
                    .accessibilityLabel("Destination branch")
                }
                if let owner = otherWorktree(batch.target.name) { WorktreeLocation(owner: owner) }
                VStack(alignment: .leading, spacing: zoom(5)) {
                    HStack {
                        Text(batch.operation == .revert ? "Revert order" : "Apply order").font(zoom.font(.callout).weight(.medium))
                        Spacer()
                        if let last = batch.removals.last {
                            Button(zoomed: "Undo remove", action: batch.undoRemoval)
                                .buttonStyle(.link).font(zoom.font(.caption))
                                .help("Restore “" + last.commit.subject + "”")
                        }
                        Text(batch.countLabel).font(zoom.font(.caption)).foregroundStyle(.secondary)
                    }
                    if batch.commits.isEmpty {
                        Text("No commits to apply").font(zoom.font(.callout)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: zoom(36))
                            .background(theme.workspace.history, in: RoundedRectangle(cornerRadius: zoom(5)))
                    } else {
                        OrderedCommitList(commits: batch.commits, operation: batch.operation, onRemove: batch.remove) { offsets, destination in
                            batch.commits.move(fromOffsets: offsets, toOffset: destination)
                        }
                        .frame(height: min(batch.squash ? 148 : 180, CGFloat(batch.commits.count) * 29))
                    }
                }
                if batch.operation == .revert {
                    Text("Create one revert commit for each entry on “" + batch.target.name + "”, in the order shown.")
                        .font(zoom.font(.callout)).foregroundStyle(.secondary)
                } else {
                    HStack(spacing: zoom(8)) {
                        modeButton("Separate commits", detail: "Keep each commit message", icon: "square.stack.3d.up", combined: false)
                        modeButton("Squash into one", detail: "Use one commit message", icon: "square.stack.3d.down.right", combined: true)
                    }
                }
                if batch.squash {
                    VStack(alignment: .leading, spacing: zoom(5)) {
                        Text("Squashed commit message").font(zoom.font(.callout).weight(.medium))
                        TextField("Commit message", text: Binding(get: { batch.message }, set: { batch.customMessage = $0 }), axis: .vertical)
                            .textFieldStyle(.plain).lineLimit(2...4)
                            .padding(zoom(8))
                            .background(theme.workspace.history, in: RoundedRectangle(cornerRadius: zoom(5)))
                            .overlay { RoundedRectangle(cornerRadius: zoom(5)).strokeBorder(theme.workspace.divider) }
                    }
                }
                if batch.hasMerge {
                    if batch.commonParentCount > 1 {
                        Picker("Mainline for merge commits", selection: $batch.mainline) {
                            ForEach(1...batch.commonParentCount, id: \.self) { Text("Parent \($0)").tag($0) }
                        }
                    } else {
                        Text("Merge commits use their first parent as the mainline.").font(zoom.font(.callout)).foregroundStyle(.secondary)
                    }
                }
            }.padding(.horizontal, zoom(18)).padding(.vertical, zoom(14))
            Divider()
            HStack {
                Button("Add from graph…", systemImage: "plus") { addFromGraph(batch) }
                Spacer()
                Button(zoomed: "Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(zoomed: batch.squash ? "Squash and cherry-pick" : batch.operation.rawValue + " " + batch.countLabel, action: apply)
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(batch.commits.isEmpty || (batch.squash && batch.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }.padding(.horizontal, zoom(18)).padding(.vertical, zoom(11)).background(theme.workspace.panel)
        }
        .frame(width: zoom(510)).background(theme.workspace.sidebar)
    }

    private func modeButton(_ title: String, detail: String, icon: String, combined: Bool) -> some View {
        let selected = batch.squash == combined
        return Button { batch.squash = combined } label: {
            HStack(spacing: zoom(8)) {
                Image(systemName: icon).foregroundStyle(selected ? theme.workspace.accent : Color.secondary)
                VStack(alignment: .leading, spacing: zoom(3)) {
                    Text(title).font(zoom.font(.callout).weight(.semibold))
                    Text(detail).font(zoom.font(.caption)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? theme.workspace.accent : Color.secondary)
            }
            .padding(zoom(9))
            .background(selected ? theme.workspace.accent.opacity(0.10) : theme.workspace.panel,
                        in: RoundedRectangle(cornerRadius: zoom(6)))
            .overlay { RoundedRectangle(cornerRadius: zoom(6)).strokeBorder(selected ? theme.workspace.accent.opacity(0.75) : theme.workspace.divider) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title).accessibilityHint(detail)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func apply() {
        guard let first = batch.commits.first else { return }
        let plan = CommitBatchPlan(commits: batch.commits, squashMessage: batch.squash ? batch.message : nil)
        let action = RevisionAction(operation: batch.operation.revisionOperation, source: RevisionPoint(commit: first.id), target: batch.target,
                                    mainline: batch.hasMerge ? batch.mainline : nil, reviewedWorktree: otherWorktree(batch.target.name)?.id, batchPlan: plan)
        dismiss()
        run(action)
    }
}

struct OrderedCommitList: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let commits: [GitCommit]
    var operation: CommitBatchOperation = .cherryPick
    var onRemove: ((GitCommit) -> Void)? = nil
    var onMove: ((IndexSet, Int) -> Void)? = nil

    var body: some View {
        Group {
            if let onMove {
                List {
                    ForEach(Array(commits.enumerated()), id: \.element.id) { index, commit in
                        row(commit, at: index)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                    .onMove(perform: onMove)
                }
                .listStyle(.plain)
                .environment(\.defaultMinListRowHeight, 29)
                .contentMargins(0, for: .scrollContent)
                .scrollContentBackground(.hidden)
                .accessibilityLabel("Commit apply order")
            } else {
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(commits.indices, id: \.self) { index in
                            row(commits[index], at: index)
                        }
                    }
                }
            }
        }
        .background(theme.workspace.history, in: RoundedRectangle(cornerRadius: zoom(5)))
        .overlay { RoundedRectangle(cornerRadius: zoom(5)).strokeBorder(theme.workspace.divider).allowsHitTesting(false) }
    }

    private func row(_ commit: GitCommit, at index: Int) -> some View {
        HStack(spacing: zoom(8)) {
            if onMove != nil {
                Image(systemName: "line.3.horizontal")
                    .font(zoom.font(.caption2)).foregroundStyle(.secondary)
                    .help("Drag to change apply order").accessibilityHidden(true)
            }
            Text(String(index + 1)).font(zoom.font(.caption).monospacedDigit()).foregroundStyle(.secondary)
                .frame(minWidth: zoom(16), alignment: .trailing)
            Text(commit.shortID).font(zoom.font(.caption).monospaced()).foregroundStyle(theme.workspace.accent)
            Text(commit.subject).lineLimit(1).help(commit.subject)
            Spacer(minLength: 0)
            if let onRemove {
                Button { onRemove(commit) } label: {
                    Image(systemName: "xmark").font(zoom.font(.caption).weight(.medium))
                        .frame(width: zoom(22), height: zoom(22)).contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Remove from " + operation.gitCommand)
                .accessibilityLabel("Remove " + commit.shortID + " from " + operation.gitCommand)
            }
        }
        .font(zoom.font(.callout)).padding(.horizontal, zoom(8)).frame(height: zoom(29))
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if index < commits.count - 1 { Divider().padding(.horizontal, zoom(8)) }
        }
    }
}
