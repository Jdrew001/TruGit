import Foundation

/// A ref and the exact revision the user saw when opening the action panel.
struct RevisionPoint: Hashable, Identifiable {
    let reference: RepositoryReference?
    let oid: String
    let name: String
    var id: String { reference?.id ?? oid }
    var isLocal: Bool { reference?.kind == .local }
    var isRemote: Bool { reference?.kind == .remote }
    var shortID: String { String(oid.prefix(8)) }
    var icon: String { reference?.kind.icon ?? "circle.circle" }

    init(_ ref: RepositoryReference) {
        reference = ref
        oid = ref.commitID
        name = ref.name
    }

    init(commit: String) {
        reference = nil
        oid = commit
        name = String(commit.prefix(8))
    }

    func validate(in root: URL) async throws {
        guard let reference else { return }
        let data = try await GitRepository.git(["rev-parse", "--verify", reference.id + "^{commit}"], in: root)
        guard String(decoding: data.dropLast(), as: UTF8.self) == oid else {
            throw RepositoryReadError.commandFailed("“" + name + "” moved. Open Branch Actions again to review its latest commit.")
        }
    }
}

enum RevisionOperation: String, Hashable, CaseIterable, Identifiable {
    case merge = "Merge"
    case fastForward = "Fast-forward"
    case rebase = "Rebase"
    case cherryPick = "Cherry-pick"
    case revert = "Revert commit"
    case push = "Push"
    case forcePush = "Force push with lease"
    case checkout = "Switch branch"
    case reset = "Reset branch"
    case createBranch = "Create branch"
    case rename = "Rename branch"
    case tag = "Create tag"
    case publish = "Publish branch"

    var namesRef: Bool { self == .createBranch || self == .rename || self == .tag || self == .publish }

    var id: Self { self }
    var isResetOrRevert: Bool { self == .reset || self == .revert }
    var pushes: Bool { self == .push || self == .forcePush || self == .publish }
    func checkoutBranch(source: RevisionPoint, target: RevisionPoint) -> RevisionPoint? {
        switch self {
        case .checkout, .rebase: source
        case .merge, .fastForward, .cherryPick, .revert, .reset: target
        default: nil
        }
    }

    var usesMainline: Bool { self == .cherryPick || self == .revert }

    var icon: String {
        switch self {
        case .merge: "arrow.triangle.merge"
        case .fastForward: "forward.end"
        case .rebase: "arrow.turn.up.right"
        case .cherryPick: "arrow.down.to.line"
        case .revert: "arrow.uturn.backward"
        case .push, .publish: "arrow.up.to.line"
        case .forcePush: "arrow.up.circle.fill"
        case .checkout: "arrow.triangle.branch"
        case .reset: "clock.arrow.circlepath"
        case .createBranch: "plus"
        case .rename: "pencil"
        case .tag: "tag"
        }
    }

    func available(from source: RevisionPoint, to target: RevisionPoint, current: String) -> Bool {
        switch self {
        case .createBranch, .tag: true
        case .rename, .publish: source.isLocal
        case .checkout: source.isLocal && source.name != current
        case .rebase: source.isLocal && source.id != target.id
        case .push, .forcePush: source.isLocal && target.isRemote && target.reference?.remoteTarget != nil
        case .reset: target.isLocal
        case .revert: target.isLocal
        case .cherryPick, .merge, .fastForward: target.isLocal && source.id != target.id
        }
    }

    func explanation(_ source: RevisionPoint, _ target: RevisionPoint) -> String {
        switch self {
        case .merge: "Merge “\(source.name)” into “\(target.name)” with a merge commit."
        case .fastForward: "Advance “\(target.name)” to \(source.shortID) only if its history is a direct ancestor."
        case .rebase: "Replay the commits from “\(source.name)” on top of “\(target.name)”. This rewrites “\(source.name)”."
        case .cherryPick: "Apply the changes from commit \(source.shortID) as a new commit on “\(target.name)”."
        case .revert: "Create a commit on “\(target.name)” that reverses the changes introduced by \(source.shortID)."
        case .push: "Push “\(source.name)” to “\(target.name)”. Git checks that the remote can fast-forward."
        case .forcePush: "Move “\(target.reference?.remoteTarget?.displayName ?? target.name)” to \(source.shortID). This can remove commits from the remote branch. Git requires its current tip to match \(target.shortID)."
        case .publish: "Create a remote branch from “\(source.name)” and set it as the upstream. The remote branch name must be new."
        case .createBranch: "Create a local branch at \(source.shortID) and keep your current branch checked out."
        case .rename: "Rename local branch “\(source.name)”. Its remote branch keeps its existing name."
        case .tag: "Tag commit \(source.shortID). Add a message to create an annotated tag."
        case .reset: "Reset the local branch “\(target.name)” from \(target.shortID) to \(source.shortID)."
        case .checkout: "Switch this worktree to “\(source.name)”."
        }
    }
}

enum BranchResetMode: String, CaseIterable, Identifiable {
    case soft, mixed, hard
    var id: Self { self }
    var detail: String {
        switch self {
        case .soft: "Keep staged changes and working files as they are. Moving back leaves the changes from later commits staged."
        case .mixed: "Keep working files and reset the index. Changes become unstaged."
        case .hard: "Replace the index and tracked files. Uncommitted edits and untracked files blocking checkout may be lost."
        }
    }
}

struct RevisionAction {
    let operation: RevisionOperation
    let source: RevisionPoint
    let target: RevisionPoint
    let mainline: Int?
    var reviewedWorktree: URL?
    var batchPlan: CommitBatchPlan?
    var resetMode: BranchResetMode = .soft
    var name = ""
    var tagMessage = ""
    var remoteName = ""
    var pushTagTo: String?

    func run(in root: URL) async throws {
        if let reviewedWorktree, reviewedWorktree.resolvingSymlinksInPath() != root.resolvingSymlinksInPath() {
            throw RepositoryReadError.commandFailed("The destination worktree changed. Review the action again.")
        }
        guard try await GitIntegration.read(in: root) == nil else {
            throw RepositoryReadError.commandFailed("Finish the current Git operation first.")
        }
        try await source.validate(in: root)
        if !operation.namesRef && operation != .checkout {
            try await target.validate(in: root)
        }
        try await strategy.run(self, in: root)
    }

    private var strategy: any RevisionOperationStrategy {
        switch operation {
        case .merge: MergeRevisionStrategy()
        case .fastForward: FastForwardRevisionStrategy()
        case .rebase: RebaseRevisionStrategy()
        case .cherryPick: CherryPickRevisionStrategy()
        case .revert: RevertRevisionStrategy()
        case .push: PushRevisionStrategy()
        case .forcePush: ForcePushRevisionStrategy()
        case .checkout: CheckoutRevisionStrategy()
        case .reset: ResetRevisionStrategy()
        case .createBranch: CreateBranchRevisionStrategy()
        case .rename: RenameBranchRevisionStrategy()
        case .tag: CreateTagRevisionStrategy()
        case .publish: PublishRevisionStrategy()
        }
    }

    fileprivate func validatedName() throws -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.hasPrefix("-"), !name.hasPrefix("@{-") else {
            throw RepositoryReadError.commandFailed("Enter a valid Git reference name.")
        }
        return name
    }

    fileprivate func checkoutDestination(in root: URL) async throws {
        guard let branch = operation.checkoutBranch(source: source, target: target) else {
            throw RepositoryReadError.invalidOutput
        }
        try await switchTo(branch, in: root)
    }

    static func pushTag(_ name: String, at commit: String, to remote: String, in root: URL) async throws {
        let remotes = try await GitRepository.git(["remote"], in: root)
        guard String(decoding: remotes, as: UTF8.self).split(separator: "\n").contains(Substring(remote)) else {
            throw RepositoryReadError.commandFailed("The selected remote is no longer configured.")
        }
        let ref = "refs/tags/" + name
        let object = try await GitRepository.git(["show-ref", "--verify", "--hash", ref], in: root)
        let oid = String(decoding: object.dropLast(), as: UTF8.self)
        let peeled = try await GitRepository.git(["rev-parse", "--verify", oid + "^{commit}"], in: root)
        guard String(decoding: peeled.dropLast(), as: UTF8.self) == commit else {
            throw RepositoryReadError.commandFailed("The tag moved. Refresh and review its commit before pushing.")
        }
        _ = try await GitRepository.git(["push", "--no-follow-tags", "--", remote, oid + ":" + ref], in: root)
    }

    fileprivate func switchTo(_ point: RevisionPoint, in root: URL) async throws {
        guard point.isLocal else { throw RepositoryReadError.commandFailed("Choose a local branch for this operation.") }
        let head = try await GitRepository.git(["symbolic-ref", "-q", "HEAD"], in: root, accepting: [0, 1])
        if String(decoding: head.dropLast(), as: UTF8.self) != point.id {
            guard reviewedWorktree == nil else {
                throw RepositoryReadError.commandFailed("“" + point.name + "” is no longer checked out here. Review the action again.")
            }
            try await GitBranchAction.switchTo(point.name).run(in: root)
        }
    }
}

private protocol RevisionOperationStrategy {
    func run(_ action: RevisionAction, in root: URL) async throws
}

private protocol CheckedOutRevisionCommand: RevisionOperationStrategy {
    func arguments(for action: RevisionAction) -> [String]
}

private extension CheckedOutRevisionCommand {
    func run(_ action: RevisionAction, in root: URL) async throws {
        try await action.checkoutDestination(in: root)
        _ = try await GitRepository.git(arguments(for: action), in: root)
    }
}

private final class MergeRevisionStrategy: CheckedOutRevisionCommand {
    func arguments(for action: RevisionAction) -> [String] {
        let kind = action.source.reference == nil ? "commit" : "branch"
        let message = "Merge \(kind) '\(action.source.name)' into '\(action.target.name)'"
        return ["merge", "--no-ff", "--no-squash", "--no-autostash", "--no-edit", "-m", message, "--", action.source.oid]
    }
}

private final class FastForwardRevisionStrategy: CheckedOutRevisionCommand {
    func arguments(for action: RevisionAction) -> [String] {
        ["merge", "--ff-only", "--no-squash", "--no-autostash", "--", action.source.oid]
    }
}

private final class RebaseRevisionStrategy: CheckedOutRevisionCommand {
    func arguments(for action: RevisionAction) -> [String] {
        ["rebase", "--no-autostash", "--no-update-refs", action.target.oid]
    }
}

private final class CherryPickRevisionStrategy: RevisionOperationStrategy {
    func run(_ action: RevisionAction, in root: URL) async throws {
        try await applyCommit(.cherryPick, action: action, in: root)
    }
}

private final class RevertRevisionStrategy: RevisionOperationStrategy {
    func run(_ action: RevisionAction, in root: URL) async throws {
        try await applyCommit(.revert, action: action, in: root)
    }
}

private func applyCommit(_ operation: CommitBatchOperation, action: RevisionAction, in root: URL) async throws {
    try await action.checkoutDestination(in: root)
    if let batchPlan = action.batchPlan {
        try await batchPlan.run(operation, in: root, onto: action.target, mainline: action.mainline)
        return
    }
    let parent = action.mainline.map { ["-m", String($0)] } ?? []
    _ = try await GitRepository.git([operation.gitCommand, "--no-edit"] + parent + [action.source.oid], in: root)
}

private final class PushRevisionStrategy: RevisionOperationStrategy {
    func run(_ action: RevisionAction, in root: URL) async throws {
        let remote = try await reviewedPushTarget(for: action, in: root)
        _ = try await GitRepository.git(["push", "--", remote.remote, action.source.oid + ":" + remote.ref], in: root)
    }
}

private final class ForcePushRevisionStrategy: RevisionOperationStrategy {
    func run(_ action: RevisionAction, in root: URL) async throws {
        let remote = try await reviewedPushTarget(for: action, in: root)
        let lease = "--force-with-lease=" + remote.ref + ":" + action.target.oid
        _ = try await GitRepository.git(["push", lease, "--", remote.remote, action.source.oid + ":" + remote.ref], in: root)
    }
}

private func reviewedPushTarget(for action: RevisionAction, in root: URL) async throws -> RemoteBranchTarget {
    guard action.source.isLocal, let ref = action.target.reference, ref.kind == .remote,
          let remote = ref.remoteTarget, try await RemoteBranchTarget.resolve(ref, in: root) == remote else {
        throw RepositoryReadError.commandFailed("The remote branch mapping changed. Review the destination again.")
    }
    return remote
}

private final class CheckoutRevisionStrategy: RevisionOperationStrategy {
    func run(_ action: RevisionAction, in root: URL) async throws {
        try await action.switchTo(action.source, in: root)
    }
}

private final class ResetRevisionStrategy: RevisionOperationStrategy {
    func run(_ action: RevisionAction, in root: URL) async throws {
        if action.resetMode == .hard {
            let repo = try await GitRepository.read(at: root)
            guard repo.branch == action.target.name || repo.changes.isEmpty else {
                throw RepositoryReadError.commandFailed("Switch to the target branch first or save this worktree’s uncommitted changes.")
            }
        }
        try await action.checkoutDestination(in: root)
        _ = try await GitRepository.git(["reset", "--" + action.resetMode.rawValue, action.source.oid], in: root)
    }
}

private final class CreateBranchRevisionStrategy: RevisionOperationStrategy {
    func run(_ action: RevisionAction, in root: URL) async throws {
        let name = try action.validatedName()
        _ = try await GitRepository.git(["branch", "--", name, action.source.oid], in: root)
    }
}

private final class RenameBranchRevisionStrategy: RevisionOperationStrategy {
    func run(_ action: RevisionAction, in root: URL) async throws {
        let name = try action.validatedName()
        guard action.source.isLocal else { throw RepositoryReadError.commandFailed("Choose a local branch to rename.") }
        _ = try await GitRepository.git(["branch", "-m", "--", action.source.name, name], in: root)
    }
}

private final class CreateTagRevisionStrategy: RevisionOperationStrategy {
    func run(_ action: RevisionAction, in root: URL) async throws {
        let name = try action.validatedName()
        let message = action.tagMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        let annotation = message.isEmpty ? [] : ["-a", "-m", message]
        _ = try await GitRepository.git(["tag"] + annotation + ["--", name, action.source.oid], in: root)
        guard let remote = action.pushTagTo else { return }
        do {
            try await RevisionAction.pushTag(name, at: action.source.oid, to: remote, in: root)
        } catch {
            let recovery = "Created “\(name)” locally. Pushing to “\(remote)” failed. Retry from the tag’s sidebar menu."
            throw RepositoryReadError.commandFailed(recovery + "\n\n" + error.localizedDescription)
        }
    }
}

private final class PublishRevisionStrategy: RevisionOperationStrategy {
    func run(_ action: RevisionAction, in root: URL) async throws {
        let name = try action.validatedName()
        let remote = action.remoteName
        guard action.source.isLocal, !remote.isEmpty else { throw RepositoryReadError.commandFailed("Choose a remote.") }
        let configured = try await GitRepository.git(["remote"], in: root)
        guard String(decoding: configured, as: UTF8.self).split(separator: "\n").contains(Substring(remote)) else {
            throw RepositoryReadError.commandFailed("The selected remote is no longer configured.")
        }
        let destination = "refs/heads/" + name
        _ = try await GitRepository.git(["check-ref-format", destination], in: root)
        let lease = "--force-with-lease=" + destination + ":"
        _ = try await GitRepository.git(["push", "--set-upstream", lease, "--", remote,
                                         action.source.id + ":" + destination], in: root)
    }
}
