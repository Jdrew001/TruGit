import SwiftUI

/// One displayed name can point to several independently actionable Git refs.
struct GraphReferenceBadge: Identifiable, Sendable {
    let name: String
    let reference: RepositoryReference
    let remotes: [RepositoryReference]
    var ghostOf: RepositoryReference?

    var id: String { ghostOf.map { "behind:" + $0.id } ?? reference.id }
    var isUpstreamGhost: Bool { ghostOf != nil }
    var behindCount: Int { (ghostOf ?? reference).upstreamBehindCount }
    var references: [RepositoryReference] {
        if isUpstreamGhost { return [reference] }
        return reference.kind == .remote ? remotes : [reference] + remotes
    }

    var upstreamStatus: String? {
        guard isUpstreamGhost else { return nil }
        return name + " is behind " + reference.name
    }

    var behindDetail: String? {
        guard behindCount > 0 else { return nil }
        let count = behindCount == 1 ? "1 commit behind" : "\(behindCount) commits behind"
        if isUpstreamGhost { return count }
        guard let upstream = reference.upstreamID?.split(separator: "/", maxSplits: 2).last else { return count }
        return count + " " + upstream
    }

    static func upstreamGhosts(_ references: [RepositoryReference], currentBranch: String) -> [Self] {
        let byID = Dictionary(uniqueKeysWithValues: references.map { ($0.id, $0) })
        return references.compactMap { local -> Self? in
            guard local.kind == .local, local.upstreamBehindCount > 0,
                  let upstreamID = local.upstreamID, let upstream = byID[upstreamID], upstream.kind != .tag else { return nil }
            return Self(name: local.name, reference: upstream, remotes: [], ghostOf: local)
        }.sorted { left, right in
            if (left.name == currentBranch) != (right.name == currentBranch) { return left.name == currentBranch }
            return left.name.localizedStandardCompare(right.name) == .orderedAscending
        }
    }

    static func grouped(_ references: [RepositoryReference], currentBranch: String, remoteNames: [String]) -> [Self] {
        let prefixes = remoteNames.sorted { $0.count > $1.count }.map { $0 + "/" }
        let branches = Dictionary(grouping: references.filter { $0.kind != .tag }) { ref in
            guard ref.kind == .remote else { return ref.name }
            if let target = ref.remoteTarget { return target.name }
            if let prefix = prefixes.first(where: { ref.name.hasPrefix($0) }) {
                return String(ref.name.dropFirst(prefix.count))
            }
            return ref.name.split(separator: "/", maxSplits: 1).last.map(String.init) ?? ref.name
        }
        var badges = branches.compactMap { name, refs -> Self? in
            let local = refs.first { $0.kind == .local }
            let remotes = refs.filter { $0.kind == .remote }.sorted { $0.id < $1.id }
            guard let primary = local ?? remotes.first else { return nil }
            return Self(name: name, reference: primary, remotes: remotes)
        }
        badges += references.filter { $0.kind == .tag }.map { Self(name: $0.name, reference: $0, remotes: []) }
        let current = RepositoryReference.Kind.local.prefix + currentBranch
        return badges.sorted { left, right in
            if (left.id == current) != (right.id == current) { return left.id == current }
            if left.reference.kind != right.reference.kind && (left.reference.kind == .tag || right.reference.kind == .tag) {
                return right.reference.kind == .tag
            }
            return left.name.localizedStandardCompare(right.name) == .orderedAscending
        }
    }

    func width(checkedOut: Bool) -> CGFloat {
        let checkedOut = checkedOut && !isUpstreamGhost
        let font = NSFont.systemFont(ofSize: 11, weight: checkedOut ? .semibold : .medium)
        let nameWidth = (name as NSString).size(withAttributes: [.font: font]).width
        let paired = reference.kind == .local && !remotes.isEmpty
        let indicatorWidth = behindCount > 0 ? CGFloat(16 + String(behindCount).count * 6) : 21
        return ceil(nameWidth) + 10 + indicatorWidth + (paired ? 17 : 0) + (checkedOut ? 15 : 0)
    }
}

/// The branch name opens the local tip when available. Each location opens its own tip.
struct BranchLocationLabel<MenuItems: View>: View {
    @Environment(\.appZoomLevel) private var zoom
    let badge: GraphReferenceBadge
    let repository: URL
    var checkedOut = false
    let select: (RepositoryReference) -> Void
    let checkout: (RepositoryReference) -> Void
    let drop: (BranchDrag, RevisionPoint) -> Bool
    @ViewBuilder let menu: (RepositoryReference) -> MenuItems

    var body: some View {
        HStack(spacing: 0) {
            target(badge.reference) {
                HStack(spacing: zoom(4)) {
                    if checkedOut {
                        Image(systemName: "checkmark").fontWeight(.bold).frame(width: zoom(11))
                    }
                    Text(verbatim: badge.name)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if badge.behindCount > 0 {
                        BranchBehindCount(count: badge.behindCount).opacity(0.78)
                    } else if badge.reference.kind != .remote || badge.remotes.count == 1 {
                        glyph(badge.reference)
                    }
                }
            }
            if badge.remotes.count > 1 {
                Menu {
                    ForEach(badge.remotes) { remote in
                        Menu(remote.name) {
                            Button("Show in Graph") { select(remote) }
                            menu(remote)
                        }
                    }
                } label: {
                    if badge.remotes.allSatisfy(\.isGitHubRemote) {
                        glyph(badge.remotes[0])
                    } else {
                        Image(systemName: "globe").frame(width: zoom(19))
                    }
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Remotes for " + badge.name)
                .help(badge.remotes.map(\.name).joined(separator: ", "))
            } else if badge.reference.kind == .local, let remote = badge.remotes.first {
                target(remote) { glyph(remote) }.fixedSize()
            }
        }
    }

    private func glyph(_ ref: RepositoryReference) -> some View {
        ReferenceLocationIcon(reference: ref).frame(width: zoom(17), height: zoom(17))
    }

    private func target(_ ref: RepositoryReference, @ViewBuilder content: () -> some View) -> some View {
        let location = checkedOut && ref.kind == .local ? "checked-out local branch" : ref.locationLabel
        let upstreamStatus = badge.upstreamStatus
        let behind = ref.id == badge.reference.id ? badge.behindDetail : nil
        let hint = [upstreamStatus ?? (ref.name + " · " + location), behind, String(ref.commitID.prefix(7))]
            .compactMap { $0 }.joined(separator: " · ")
        return content()
            .contentShape(Rectangle())
            .modifier(BranchDragControl(reference: ref, repository: repository, onSelect: select, onCheckout: checkout, onDrop: drop))
            .contextMenu { menu(ref) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(upstreamStatus ?? (ref.name + ", " + location))
            .accessibilityValue(behind ?? "")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { select(ref) }
            .help(hint)
    }
}

struct BranchBehindCount: View {
    @Environment(\.appZoomLevel) private var zoom
    let count: Int

    var body: some View {
        HStack(spacing: zoom(2)) {
            Image(systemName: "arrow.down").font(.system(size: zoom(8), weight: .semibold))
            Text(count, format: .number).monospacedDigit()
        }
        .font(.system(size: zoom(10), weight: .medium))
        .fixedSize()
        .accessibilityHidden(true)
    }
}

struct ReferenceLocationIcon: View {
    @Environment(\.appZoomLevel) private var zoom
    let reference: RepositoryReference
    var size: CGFloat = 13

    var body: some View {
        Group {
            if reference.isGitHubRemote {
                Image("GitHubMark").resizable().scaledToFit()
            } else {
                Image(systemName: symbol).resizable().scaledToFit()
            }
        }
        .frame(width: zoom(size), height: zoom(size))
        .accessibilityHidden(true)
    }

    private var symbol: String {
        switch reference.kind {
        case .local: "laptopcomputer"
        case .remote: "globe"
        case .tag: "tag"
        }
    }
}
