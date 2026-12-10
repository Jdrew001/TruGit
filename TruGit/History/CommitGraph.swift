import SwiftUI

enum HistorySelection: Hashable {
    case workInProgress
    case stash(String)
    case commit(String)
    case commits([String])

    static func selectedCommits(_ ids: [String]) -> Self? {
        guard let first = ids.first else { return nil }
        return ids.count == 1 ? .commit(first) : .commits(ids)
    }
}

struct BranchColors: Sendable {
    private(set) var byReference: [String: Int] = [:]
    private(set) var byTip: [String: Int] = [:]

    private let currentBranchIndex: Int?
    private static let currentBranchAccent = 4
    private static let paletteSize = AppTheme.trugit.branches.labels.count

    func currentBranchColor(using theme: AppTheme) -> Color {
        currentBranchIndex.map { Color(nsColor: Self.native($0, using: theme)) } ?? .secondary
    }

    init(references: [RepositoryReference], currentBranch: String) {
        let branches = references.filter { $0.kind != .tag }.sorted { $0.id < $1.id }
        let currentID = RepositoryReference.Kind.local.prefix + currentBranch
        var used: Set<Int> = branches.contains(where: { $0.id == currentID }) ? [Self.currentBranchAccent] : []
        for branch in branches {
            let index = branch.id == currentID ? Self.currentBranchAccent : Self.availableColor(for: branch.id, used: used)
            used.insert(index)
            byReference[branch.id] = index
            if byTip[branch.commitID] == nil || branch.id == currentID {
                byTip[branch.commitID] = index
            }
        }
        currentBranchIndex = byReference[currentID]
    }

    private static func availableColor(for ref: String, used: Set<Int>) -> Int {
        guard used.count < paletteSize else { return used.count }
        let hash = ref.utf8.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
        var index = Int(hash) % paletteSize
        while used.contains(index) { index = (index + 1) % paletteSize }
        return index
    }

    static func graph(_ index: Int, using theme: AppTheme) -> NSColor {
        let strokes = theme.branches.strokes
        if index < strokes.count { return strokes[index] }
        let color = native(index, using: theme)
        return color.blended(withFraction: 0.20, of: .black) ?? color
    }

    func graphColor(for reference: RepositoryReference, using theme: AppTheme) -> Color {
        byReference[reference.id].map { Color(nsColor: Self.graph($0, using: theme)) } ?? .orange
    }

    private static func native(_ index: Int, using theme: AppTheme) -> NSColor {
        let labels = theme.branches.labels
        if index < labels.count { return labels[index] }
        // Additional refs use intermediate tones within the same teal-to-pink range.
        let offset = CGFloat(index - paletteSize + 1)
        let degrees = 168 + 153 * (offset * 0.61803398875).truncatingRemainder(dividingBy: 1)
        let saturation = 0.46 + 0.28 * (offset * 0.41421356237).truncatingRemainder(dividingBy: 1)
        // Blue and violet need more light for small branch labels on the sidebar.
        let blueWeight = max(0, 1 - abs(degrees - 247) / 60)
        return NSColor(hue: degrees / 360, saturation: saturation * (1 - 0.49 * blueWeight), brightness: 1, alpha: 1)
    }

    func color(for reference: RepositoryReference, using theme: AppTheme) -> Color {
        byReference[reference.id].map { Color(nsColor: Self.native($0, using: theme)) } ?? .orange
    }
}

struct CommitGraph: Sendable {
    struct Lane: Equatable, Sendable {
        let target: String
        let color: Int
        var isWorkingTree = false
    }

    struct Segment: Sendable {
        enum Style: Sendable { case commit, workingTree, stash }

        let fromLane: Int
        let toLane: Int
        let fromHeight: Double
        let toHeight: Double
        let color: Int
        var style: Style = .commit
    }

    struct Row: Identifiable, Sendable {
        let commit: GitCommit
        let column: Int
        let color: Int
        let segments: [Segment]
        var id: String { commit.id }
    }

    struct StashRow: Sendable {
        let stash: GitStash
        let baseRowIndex: Int?
        let lane: Int
    }

    private struct StashConnection: Sendable {
        let lane: Int
        let startRow: Int
        let baseRow: Int
    }

    let stashRows: [StashRow]
    let stashLaneCount: Int
    private let stashConnections: [StashConnection]
    let id = UUID()
    let indexByID: [String: Int]
    private let historyIndexByID: [String: Int]
    let rows: [Row]
    let laneCount: Int

    let hasWorkingTree: Bool

    init(commits: [GitCommit], hasWorkingTree: Bool = false, head: String? = nil, tipColors: [String: Int] = [:],
         pinnedTips: [String] = [], stashes: [GitStash] = []) {
        self.hasWorkingTree = hasWorkingTree
        let ordered = Self.prioritizing(pinnedTips, in: commits)
        let indexByID = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1.id, $0) })
        self.indexByID = indexByID
        let stashLayout = Self.layoutStashes(stashes, in: indexByID)
        stashRows = stashLayout.rows
        stashConnections = stashLayout.connections
        stashLaneCount = stashLayout.laneCount
        var layout = GraphLayout(workingTreeParent: hasWorkingTree ? head : nil, tipColors: tipColors,
                                 laneOffset: stashLayout.laneCount)
        rows = ordered.map { layout.add($0) }
        historyIndexByID = Dictionary(uniqueKeysWithValues: commits.enumerated().map { ($1.id, $0) })
        laneCount = stashLayout.laneCount + layout.maximumLanes
    }

    private static func layoutStashes(
        _ stashes: [GitStash], in indexByID: [String: Int]
    ) -> (rows: [StashRow], connections: [StashConnection], laneCount: Int) {
        let bases = stashes.map { indexByID[$0.baseCommitID] }
        // Connect nearer bases from the lanes closest to the commit graph.
        let visibleBases = Set(bases.compactMap { $0 }).sorted(by: >)
        let offset = bases.contains(nil) ? 1 : 0
        let lanes = Dictionary(uniqueKeysWithValues: visibleBases.enumerated().map { ($1, $0 + offset) })
        var connections: [StashConnection] = []
        var startedLanes = Set<Int>()
        let rows = zip(stashes, bases).enumerated().map { row, entry in
            let (stash, base) = entry
            let lane = base.flatMap { lanes[$0] } ?? 0
            if let base, startedLanes.insert(lane).inserted {
                connections.append(StashConnection(lane: lane, startRow: row, baseRow: base))
            }
            return StashRow(stash: stash, baseRowIndex: base, lane: lane)
        }
        return (rows, connections, visibleBases.count + offset)
    }

    func stashSegments(atStashRow index: Int) -> [Segment] {
        stashConnections.compactMap { connection in
            guard connection.startRow <= index else { return nil }
            return Segment(fromLane: connection.lane, toLane: connection.lane,
                           fromHeight: connection.startRow == index ? 0.5 : 0, toHeight: 1,
                           color: 0, style: .stash)
        }
    }

    func stashSegments(atCommitRow index: Int) -> [Segment] {
        stashConnections.compactMap { connection in
            guard index <= connection.baseRow else { return nil }
            let reachesBase = index == connection.baseRow
            return Segment(fromLane: connection.lane, toLane: reachesBase ? rows[index].column : connection.lane,
                           fromHeight: 0, toHeight: reachesBase ? 0.5 : 1, color: 0, style: .stash)
        }
    }

    func parentFirst(_ ids: [String]) -> [String] {
        ids.compactMap { id in historyIndexByID[id].map { (id: id, index: $0) } }
            .sorted { $0.index > $1.index }.map(\.id)
    }

    private static func prioritizing(_ tips: [String], in commits: [GitCommit]) -> [GitCommit] {
        guard !tips.isEmpty else { return commits }
        var priority = Dictionary(tips.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        // A descendant must appear before any pinned ancestor. Git supplies child-first history,
        // so a reverse pass carries each pin's priority through its descendants.
        for commit in commits.reversed() {
            for parent in commit.parents {
                if let rank = priority[parent], rank < (priority[commit.id] ?? tips.count) {
                    priority[commit.id] = rank
                }
            }
        }
        var groups = Array(repeating: [GitCommit](), count: tips.count + 1)
        for commit in commits {
            groups[priority[commit.id] ?? tips.count].append(commit)
        }
        return groups.flatMap { $0 }
    }
}

private struct GraphLayout {
    // Empty slots are reusable. Removing a lane must never move the lanes beside it.
    private var lanes: [CommitGraph.Lane?] = []
    private var nextColor = 0
    private(set) var maximumLanes = 1

    let tipColors: [String: Int]
    let laneOffset: Int

    init(workingTreeParent: String?, tipColors: [String: Int], laneOffset: Int) {
        self.tipColors = tipColors
        self.laneOffset = laneOffset
        if let head = workingTreeParent {
            lanes = [.init(target: head, color: tipColors[head] ?? 0, isWorkingTree: true)]
            nextColor = 1
        }
    }

    mutating func add(_ commit: GitCommit) -> CommitGraph.Row {
        let existing = lanes.firstIndex { $0?.target == commit.id }
        let column = existing ?? availableColumn(near: 0)
        let incomingColor = existing.flatMap { lanes[$0]?.color }
        let color = tipColors[commit.id] ?? incomingColor ?? allocateColor()

        var segments = lanes.enumerated().compactMap { index, lane -> CommitGraph.Segment? in
            guard let lane else { return nil }
            return .init(fromLane: index + laneOffset, toLane: index + laneOffset,
                         fromHeight: 0, toHeight: lane.target == commit.id ? 0.5 : 1,
                         color: lane.color, style: lane.isWorkingTree ? .workingTree : .commit)
        }
        if let existing { lanes[existing] = nil }

        for (index, parent) in commit.parents.enumerated() {
            let destination = follow(parent, from: column, continuing: index == 0, color: color)
            segments.append(.init(fromLane: column + laneOffset, toLane: destination.column + laneOffset,
                                  fromHeight: 0.5, toHeight: 1,
                                  color: destination.color))
        }

        maximumLanes = max(maximumLanes, column + 1, lanes.count)
        return .init(commit: commit, column: column + laneOffset, color: color, segments: segments)
    }

    private mutating func follow(_ parent: String, from column: Int, continuing: Bool, color: Int) -> (column: Int, color: Int) {
        if let existing = lanes.firstIndex(where: { $0?.target == parent }), let lane = lanes[existing] {
            return (existing, lane.color)
        }
        let position = availableColumn(near: continuing ? column : column + 1)
        let parentColor = continuing ? color : (tipColors[parent] ?? allocateColor(avoiding: color))
        let lane = CommitGraph.Lane(target: parent, color: parentColor)
        if position == lanes.count { lanes.append(lane) }
        else { lanes[position] = lane }
        return (position, parentColor)
    }

    private func availableColumn(near preferred: Int) -> Int {
        lanes.indices.lazy.filter { lanes[$0] == nil }.min {
            (abs($0 - preferred), -$0) < (abs($1 - preferred), -$1)
        } ?? lanes.count
    }

    private mutating func allocateColor(avoiding adjacent: Int? = nil) -> Int {
        let used = Set(lanes.compactMap { $0?.color })
        while used.contains(nextColor) || nextColor == adjacent { nextColor += 1 }
        defer { nextColor += 1 }
        return nextColor
    }
}

