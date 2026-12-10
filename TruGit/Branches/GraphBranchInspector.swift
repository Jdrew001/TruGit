import SwiftUI

struct GraphBranchInspector: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let reference: RepositoryReference
    let atCommit: [RepositoryReference]
    let snapshot: RepositorySnapshot
    let canAct: Bool
    let select: (RepositoryReference) -> Void
    let checkout: (RepositoryReference) -> Void
    let track: (RepositoryReference) -> Void
    let push: (RepositoryReference) -> Void
    let merge: (RepositoryReference) -> Void

    @State private var comparison: (range: String, status: String)?

    private struct BranchAction {
        let title: String
        let shortTitle: String
        let perform: () -> Void
    }

    var body: some View {
        let local = snapshot.checkoutBranch(for: reference)
        let remote = reference.kind == .remote ? reference : snapshot.remoteBranch(for: reference)
        let range = local.flatMap { branch in remote.map { branch.commitID + "..." + $0.commitID } }
        VStack(alignment: .leading, spacing: zoom(7)) {
            HStack {
                Text(reference.kind == .tag ? "Tag" : reference.kind.label + " branch")
                    .font(zoom.font(.caption).weight(.medium)).foregroundStyle(.secondary)
                Spacer()
                if atCommit.count > 1 {
                    Menu("\(atCommit.count) refs") {
                        ForEach(atCommit) { ref in
                            Button(ref.kind.label + " · " + ref.name) { select(ref) }
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .tint(Color.secondary)
                    .controlSize(.small)
                    .fixedSize()
                    .accessibilityLabel("References at this commit, \(atCommit.count)")
                }
            }
            HStack(spacing: zoom(8)) {
                Label { Text(verbatim: reference.name) } icon: { ReferenceLocationIcon(reference: reference, size: 13) }
                    .font(zoom.font(.callout).weight(.semibold))
                    .foregroundStyle(snapshot.colors.color(for: reference, using: theme))
                    .lineLimit(2).truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(reference.name)
                actionControl(branchActions(local))
            }
            if let local, snapshot.isCheckedOut(local) {
                Label(reference.kind == .remote ? "Checked out locally as " + local.name : "Checked out in this worktree",
                      systemImage: "checkmark.circle.fill")
                    .font(zoom.font(.callout))
            }
            if let local, let remote {
                Text(tipSummary(local, remote))
                    .font(zoom.font(.callout)).foregroundStyle(.secondary)
            } else if reference.kind == .remote {
                Text("Create a local branch at this commit to work on " + reference.name + ".")
                    .font(zoom.font(.callout)).foregroundStyle(.secondary)
            }
            if let local, let owner = snapshot.otherWorktree(for: local.name) {
                Label(owner.isPrunable ? "Unavailable worktree: " + owner.id.lastPathComponent : "Checked out in " + owner.id.lastPathComponent,
                      systemImage: owner.isPrunable ? "exclamationmark.triangle" : "folder")
                    .font(zoom.font(.callout)).lineLimit(2).truncationMode(.middle).help(owner.id.path)
            }
        }
        .padding(zoom(10)).frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.workspace.panel, in: RoundedRectangle(cornerRadius: zoom(5)))
        .task(id: range) {
            guard let local, let remote, let range, local.commitID != remote.commitID else { return }
            guard let data = try? await GitRepository.git(["rev-list", "--left-right", "--count", range, "--"], in: snapshot.repository.root),
                  !Task.isCancelled else { return }
            let counts = String(decoding: data, as: UTF8.self).split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
            guard counts.count == 2 else { return }
            let ahead = counts[0], behind = counts[1]
            let status: String
            if ahead == 0 { status = "\(behind) \(behind == 1 ? "commit" : "commits") behind" }
            else if behind == 0 { status = "\(ahead) \(ahead == 1 ? "commit" : "commits") ahead of" }
            else { status = "\(ahead) ahead of and \(behind) behind" }
            comparison = (range, status)
        }
    }

    private func tipSummary(_ local: RepositoryReference, _ remote: RepositoryReference) -> String {
        if local.commitID == remote.commitID { return local.name + " and " + remote.name + " point to the same commit." }
        if let comparison, comparison.range == local.commitID + "..." + remote.commitID {
            return "\(local.name) is \(comparison.status) \(remote.name)."
        }
        return local.name + " is at " + local.commitID.prefix(7) + " · " + remote.name + " is at " + remote.commitID.prefix(7)
    }

    @ViewBuilder
    private func actionControl(_ actions: [BranchAction]) -> some View {
        if let primary = actions.first {
            HStack(spacing: 0) {
                Button(action: primary.perform) {
                    Text(primary.shortTitle)
                        .font(zoom.font(.caption).weight(.semibold))
                        .lineLimit(1)
                        .padding(.horizontal, zoom(8))
                        .frame(height: zoom(24))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(primary.title)
                .help(primary.title)

                if actions.count > 1 {
                    Rectangle().fill(theme.workspace.divider)
                        .frame(width: 1, height: zoom(15))
                    Menu {
                        ForEach(actions.dropFirst(), id: \.title) { action in
                            Button(zoomed: action.title, action: action.perform)
                        }
                    } label: {
                        Text(verbatim: "⋮").font(.system(size: zoom(16), weight: .semibold))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .tint(Color.secondary)
                    .frame(width: zoom(23), height: zoom(24))
                    .accessibilityLabel("More Branch Actions")
                    .help("More branch actions")
                }
            }
            .fixedSize()
            .background(theme.workspace.divider.opacity(0.55), in: RoundedRectangle(cornerRadius: zoom(5)))
            .controlSize(.small)
            .disabled(!canAct)
        }
    }

    private func branchActions(_ local: RepositoryReference?) -> [BranchAction] {
        guard reference.kind != .tag else { return [] }
        var actions: [BranchAction] = []
        if let local, !snapshot.isCheckedOut(local) {
            actions.append(BranchAction(title: snapshot.checkoutTitle(for: local), shortTitle: "Switch") { checkout(reference) })
        } else if local == nil && reference.kind == .remote {
            actions.append(BranchAction(title: "Switch to " + reference.name, shortTitle: "Switch") { checkout(reference) })
        }

        if reference.kind == .local && reference.pushUpstream == nil {
            actions.append(BranchAction(title: "Publish Branch", shortTitle: "Publish") { push(reference) })
        }
        if reference.kind == .remote, let local, local.commitID != reference.commitID {
            actions.append(BranchAction(title: "Create a local branch at the remote tip…",
                                        shortTitle: "Create Branch") { track(reference) })
        }
        if snapshot.canMergeBranches(from: reference) {
            actions.append(BranchAction(title: "Merge into…", shortTitle: "Merge") { merge(reference) })
        }
        return actions
    }
}
