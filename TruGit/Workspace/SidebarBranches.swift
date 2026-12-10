import Foundation

enum SidebarBranchOrder: String, CaseIterable {
    case ascending
    case descending

    var label: String { self == .ascending ? "A–Z" : "Z–A" }

    func precedes(_ lhs: String, _ rhs: String) -> Bool {
        lhs.localizedStandardCompare(rhs) == (self == .ascending ? .orderedAscending : .orderedDescending)
    }
}

enum SidebarBranchRow: Identifiable {
    struct Folder {
        let name: String
        let path: String
        let count: Int
        let depth: Int
        let containsCurrentBranch: Bool
        let behindBranchCount: Int
    }

    case branch(GraphReferenceBadge, name: String, depth: Int)
    case folder(Folder)

    var id: String {
        switch self {
        case .branch(let badge, _, _): badge.id
        case .folder(let folder): "branch-folder/" + folder.path
        }
    }

    static func folderKey(_ path: String, kind: RepositoryReference.Kind) -> String {
        (kind == .remote ? "remote-branch-folder/" : "branch-folder/") + path
    }

    static func inheritRemoteExpansion(in preferences: [String: Bool], badges: [GraphReferenceBadge]) -> [String: Bool] {
        let migrationKey = "split-reference-sections"
        guard preferences[migrationKey] != true else { return preferences }

        var updated = preferences
        for badge in badges {
            let parts = badge.name.split(separator: "/")
            let remoteDepth = badge.reference.remoteTarget?.remote.split(separator: "/").count ?? 1
            guard parts.count > remoteDepth + 1 else { continue }
            for depth in (remoteDepth + 1)..<parts.count {
                let group = parts.prefix(depth)
                let key = folderKey(group.joined(separator: "/"), kind: .remote)
                let original = folderKey(group.dropFirst(remoteDepth).joined(separator: "/"), kind: .local)
                if updated[key] == nil { updated[key] = preferences[original] }
            }
        }
        updated[migrationKey] = true
        return updated
    }

    static func visibleRows(_ badges: [GraphReferenceBadge], currentBranch: String?, order: SidebarBranchOrder,
                            isExpanded: (String) -> Bool) -> [Self] {
        let branches = badges.map { Path(badge: $0, components: $0.name.split(separator: "/")[...]) }
        var rows: [Self] = []
        appendRows(branches, parent: "", depth: 0, currentBranch: currentBranch, order: order, isExpanded: isExpanded, to: &rows)
        return rows
    }

    private struct Path {
        let badge: GraphReferenceBadge
        let components: ArraySlice<Substring>

        var name: Substring { components.first ?? "" }
        var next: Self { Self(badge: badge, components: components.dropFirst()) }
    }

    private static func appendRows(_ branches: [Path], parent: String, depth: Int, currentBranch: String?,
                                   order: SidebarBranchOrder, isExpanded: (String) -> Bool, to rows: inout [Self]) {
        let folders = Dictionary(grouping: branches.filter { $0.components.count > 1 }, by: \.name)
        var shownFolders = Set<Substring>()

        // Group by the first path component, keeping siblings in the chosen name order.
        for branch in branches.sorted(by: { order.precedes(String($0.name), String($1.name)) }) {
            guard branch.components.count > 1 else {
                rows.append(.branch(branch.badge, name: String(branch.name), depth: depth))
                continue
            }
            guard shownFolders.insert(branch.name).inserted, let children = folders[branch.name] else { continue }
            let name = String(branch.name)
            let path = parent + name
            rows.append(.folder(Folder(name: name, path: path, count: children.count, depth: depth,
                                       containsCurrentBranch: currentBranch?.hasPrefix(path + "/") == true,
                                       behindBranchCount: children.filter { $0.badge.behindCount > 0 }.count)))
            if isExpanded(path) {
                appendRows(children.map(\.next), parent: path + "/", depth: depth + 1,
                           currentBranch: currentBranch, order: order, isExpanded: isExpanded, to: &rows)
            }
        }
    }
}
