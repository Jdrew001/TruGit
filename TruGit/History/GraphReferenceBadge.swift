import Observation
import SwiftUI

extension RepositoryReference {
    private var copyNameTitle: String { kind == .tag ? "Copy Tag Name" : "Copy Branch Name" }

    var copyNameItem: AppMenuItem {
        AppMenuItem(copyNameTitle, systemImage: "doc.on.doc") { copyGitText(name) }
    }

    /// A commit can carry several names. Only ask for a choice when needed.
    @AppMenuBuilder
    static func copyNameItems(for references: [Self]) -> [AppMenuItem] {
        for group in [references.filter { $0.kind != .tag }, references.filter { $0.kind == .tag }] {
            if let first = group.first {
                if group.count == 1 {
                    first.copyNameItem
                } else {
                    AppMenuItem.submenu(first.copyNameTitle, systemImage: "doc.on.doc") {
                        for ref in group {
                            AppMenuItem(ref.name, systemImage: ref.kind.icon) { copyGitText(ref.name) }
                        }
                    }
                }
            }
        }
    }
}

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

    static func combiningReleasePairs(_ badges: [Self]) -> [Self] {
        let prefix = "shipstack/releases/"
        let tags = Dictionary(uniqueKeysWithValues: badges.filter { $0.reference.kind == .tag }.map { ($0.name, $0.reference) })
        var remotesByTag: [String: [RepositoryReference]] = [:]
        var pairedIDs = Set<String>()
        for badge in badges where !badge.isUpstreamGhost && badge.reference.kind == .remote && badge.name.hasPrefix(prefix) {
            let version = String(badge.name.dropFirst(prefix.count))
            guard let tag = tags[version], !badge.remotes.isEmpty,
                  badge.remotes.allSatisfy({ $0.commitID == tag.commitID }) else { continue }
            remotesByTag[tag.id, default: []].append(contentsOf: badge.remotes)
            pairedIDs.insert(badge.id)
        }
        return badges.compactMap { badge in
            if pairedIDs.contains(badge.id) { return nil }
            guard let remotes = remotesByTag[badge.id] else { return badge }
            return Self(name: badge.name, reference: badge.reference, remotes: remotes)
        }
    }

    // Keep the overflow calculation in sync with both stacks in BranchLocationLabel.
    static let iconSpacing: CGFloat = 6

    func width(checkedOut: Bool) -> CGFloat {
        let checkedOut = checkedOut && !isUpstreamGhost
        let font = NSFont.monospacedSystemFont(ofSize: 11, weight: checkedOut ? .medium : .regular)
        let nameWidth = (name as NSString).size(withAttributes: [.font: font]).width
        let gap = Self.iconSpacing
        let leadingWidth: CGFloat = checkedOut ? 10 + gap : reference.kind == .tag ? 14 + gap : 0
        let trailingWidth: CGFloat
        if behindCount > 0 {
            trailingWidth = gap + CGFloat(13 + String(behindCount).count * 6)
        } else {
            trailingWidth = showsLocationGlyph(checkedOut: checkedOut) ? 14 + gap : 0
        }
        let pairedWidth: CGFloat
        if remotes.count > 1 { pairedWidth = 19 + gap }
        else { pairedWidth = reference.kind != .remote && !remotes.isEmpty ? 14 + gap : 0 }
        return ceil(nameWidth) + 10 + leadingWidth + trailingWidth + pairedWidth
    }

    func showsLocationGlyph(checkedOut: Bool) -> Bool {
        (reference.kind == .local && !checkedOut) || (reference.kind == .remote && remotes.count == 1)
    }
}

struct GraphReferenceLayout {
    let visible: ArraySlice<GraphReferenceBadge>
    let hidden: ArraySlice<GraphReferenceBadge>

    init(_ badges: [GraphReferenceBadge], available: CGFloat, preferredID: String?,
         isCheckedOut: (RepositoryReference) -> Bool) {
        let ordered = preferredID.flatMap { id in badges.first { $0.id == id } }.map { preferred in
            [preferred] + badges.filter { $0.id != preferred.id }
        } ?? badges
        var used: CGFloat = 0
        var count = ordered.count
        for (index, badge) in ordered.enumerated() {
            used += badge.width(checkedOut: isCheckedOut(badge.reference)) + (index == 0 ? 0 : 4)
            let remaining = ordered.count - index - 1
            let overflow: CGFloat = remaining == 0 ? 0 : CGFloat(23 + String(remaining).count * 6)
            if used + overflow > available {
                let roomForTruncatedBadge = available >= 48 + overflow
                count = index == 0 && (remaining == 0 || roomForTruncatedBadge) ? 1 : index
                break
            }
        }
        visible = ordered.prefix(count)
        hidden = ordered.dropFirst(count)
    }
}

@MainActor @Observable
final class GraphReferencePromotion {
    var badgeID: String?
}

/// The branch name opens the local tip when available. Each location opens its own tip.
struct BranchLocationLabel: View {
    @Environment(\.appZoomLevel) private var zoom
    let badge: GraphReferenceBadge
    let repository: URL
    var checkedOut = false
    let select: (RepositoryReference) -> Void
    let checkout: (RepositoryReference) -> Void
    let drop: (BranchDrag, RevisionPoint) -> Bool
    @AppMenuBuilder let menu: (RepositoryReference) -> [AppMenuItem]

    var body: some View {
        let gap = zoom(GraphReferenceBadge.iconSpacing)
        HStack(spacing: gap) {
            target(badge.reference) {
                HStack(spacing: gap) {
                    if checkedOut {
                        Image(systemName: "checkmark").fontWeight(.bold).frame(width: zoom(10))
                    }
                    if badge.reference.kind == .tag { glyph(badge.reference).foregroundStyle(.secondary) }
                    Text(verbatim: badge.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .layoutPriority(1)
                    if badge.behindCount > 0 {
                        BranchBehindCount(count: badge.behindCount).opacity(0.78)
                    } else if badge.showsLocationGlyph(checkedOut: checkedOut) {
                        glyph(badge.reference)
                    }
                }
            }
            if badge.remotes.count > 1 {
                AppMenu {
                    for remote in badge.remotes {
                        AppMenuItem.submenu(remote.name, systemImage: "globe") {
                            AppMenuItem("Show in Graph", systemImage: "scope") { select(remote) }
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
                .fixedSize()
                .accessibilityLabel("Remotes for " + badge.name)
                .help(badge.remotes.map(\.name).joined(separator: ", "))
            } else if badge.reference.kind != .remote, let remote = badge.remotes.first {
                target(remote) { glyph(remote) }.fixedSize()
            }
        }
    }

    private func glyph(_ ref: RepositoryReference) -> some View {
        ReferenceLocationIcon(reference: ref).frame(width: zoom(14), height: zoom(17))
    }

    private func target(_ ref: RepositoryReference, @ViewBuilder content: () -> some View) -> some View {
        let location = checkedOut && ref.kind == .local ? "checked-out local branch" : ref.locationLabel
        let upstreamStatus = badge.upstreamStatus
        let behind = ref.id == badge.reference.id ? badge.behindDetail : nil
        let description = ref.kind == .tag ? "Tag" : ref.name + " · " + location
        let hint = [upstreamStatus ?? description, behind, String(ref.commitID.prefix(7))]
            .compactMap { $0 }.joined(separator: " · ")
        return content()
            .contentShape(Rectangle())
            .modifier(BranchDragControl(reference: ref, repository: repository, onSelect: select, onCheckout: checkout, onDrop: drop))
            .appContextMenu { menu(ref) }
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
