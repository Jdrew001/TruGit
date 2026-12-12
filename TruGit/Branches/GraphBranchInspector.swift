import SwiftUI

struct GraphBranchInspector: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
    @State private var showsReferences = false

    private struct BranchAction {
        let title: String
        let shortTitle: String
        let perform: () -> Void
    }

    var body: some View {
        let local = snapshot.checkoutBranch(for: reference)
        let remote = reference.kind == .remote ? reference : snapshot.remoteBranch(for: reference)
        let range = local.flatMap { branch in remote.map { branch.commitID + "..." + $0.commitID } }
        return VStack(alignment: .leading, spacing: zoom(5)) {
            heading
            VStack(alignment: .leading, spacing: zoom(7)) {
                branchIdentity(local)
                if showsReferences && atCommit.count > 1 {
                    referenceList(local)
                        .transition(.opacity)
                }
                branchStatus(local: local, remote: remote)
            }
            .padding(zoom(9))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.workspace.panel, in: RoundedRectangle(cornerRadius: zoom(9)))
            .overlay {
                RoundedRectangle(cornerRadius: zoom(9))
                    .strokeBorder(theme.workspace.divider)
                    .allowsHitTesting(false)
            }
        }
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

    private var heading: some View {
        HStack(spacing: zoom(5)) {
            Text(reference.kind == .tag ? "Tag" : "Worktree & Branch")
                .font(zoom.font(.caption2).weight(.semibold))
                .textCase(.uppercase).tracking(0.6)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if atCommit.count > 1 {
                Button {
                    withAnimation(WorkspaceMotion.selection(reduceMotion: reduceMotion)) {
                        showsReferences.toggle()
                    }
                } label: {
                    HStack(spacing: zoom(4)) {
                        Text("\(atCommit.count) refs").monospacedDigit()
                        Image(systemName: "chevron.down")
                            .font(.system(size: zoom(8), weight: .semibold))
                            .rotationEffect(.degrees(showsReferences ? 180 : 0))
                            .accessibilityHidden(true)
                    }
                    .font(zoom.font(.caption))
                    .padding(.horizontal, zoom(3))
                    .frame(minHeight: zoom(21))
                    .contentShape(Rectangle())
                }
                .buttonStyle(InspectorFileRowStyle())
                .fixedSize()
                .accessibilityLabel("References at this commit, \(atCommit.count)")
                .accessibilityValue(showsReferences ? "Expanded" : "Collapsed")
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, zoom(2))
    }

    private func branchIdentity(_ local: RepositoryReference?) -> some View {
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
    }

    private func referenceList(_ local: RepositoryReference?) -> some View {
        VStack(spacing: zoom(1)) {
            theme.workspace.divider.frame(height: 1).padding(.bottom, zoom(4))
            ForEach(atCommit) { ref in
                referenceRow(ref, local: local)
            }
        }
    }

    private func referenceRow(_ ref: RepositoryReference, local: RepositoryReference?) -> some View {
        let current = snapshot.isCheckedOut(ref)
        let synced = local.map { $0.upstreamID == ref.id && $0.commitID == ref.commitID } == true
        let status = current ? "HEAD" : synced ? "Synced" : ref.kind.label
        let title = ref.kind == .local ? "local/" + ref.name : ref.name
        return Button { select(ref) } label: {
            HStack(spacing: zoom(6)) {
                Text(title).monospaced().lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                Text(status)
                    .foregroundStyle(current ? theme.patch.addition : .secondary)
                    .fixedSize()
            }
            .font(zoom.font(.caption))
            .padding(.horizontal, zoom(5))
            .frame(minHeight: zoom(22))
            .contentShape(Rectangle())
        }
        .buttonStyle(InspectorFileRowStyle(selected: ref.id == reference.id))
        .accessibilityAddTraits(ref.id == reference.id ? .isSelected : [])
        .accessibilityLabel(ref.kind.label + " · " + ref.name + (current || synced ? ", " + status : ""))
        .help(ref.name)
    }

    private func branchStatus(local: RepositoryReference?, remote: RepositoryReference?) -> some View {
        VStack(alignment: .leading, spacing: zoom(4)) {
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
