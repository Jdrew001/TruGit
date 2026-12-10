import Foundation

protocol GitBranchActionStrategy: Sendable {
    var successMessage: String { get }
    var failureTitle: String { get }
    var pushDestination: String? { get }
    var returnsToHistory: Bool { get }
    var canPauseForConflicts: Bool { get }

    func run(in root: URL) async throws
}

extension GitBranchActionStrategy {
    var pushDestination: String? { nil }
    var returnsToHistory: Bool { pushDestination == nil }
    var canPauseForConflicts: Bool { false }
}

protocol GitCommandStrategy: GitBranchActionStrategy {
    var arguments: [String] { get }
}

extension GitCommandStrategy {
    func run(in root: URL) async throws {
        _ = try await GitRepository.git(arguments, in: root)
    }
}

final class PushTagStrategy: GitBranchActionStrategy {
    private let tag: RepositoryReference
    private let remote: String

    init(tag: RepositoryReference, remote: String) {
        self.tag = tag
        self.remote = remote
    }

    var successMessage: String { "Pushed tag “\(tag.name)” to \(remote)" }
    let failureTitle = "Couldn’t push tag"
    let returnsToHistory = false

    func run(in root: URL) async throws {
        try await RevisionAction.pushTag(tag.name, at: tag.commitID, to: remote, in: root)
    }
}

final class DeleteLocalTagStrategy: GitBranchActionStrategy {
    private let tag: RepositoryReference

    init(tag: RepositoryReference) {
        self.tag = tag
    }

    var successMessage: String { "Deleted local tag “\(tag.name)”" }
    let failureTitle = "Couldn’t delete local tag"

    func run(in root: URL) async throws {
        guard tag.kind == .tag, let expectedID = tag.tagObjectID else {
            throw RepositoryReadError.commandFailed("Refresh and select the tag again.")
        }
        _ = try await GitRepository.git(["update-ref", "--no-deref", "-d", tag.id, expectedID], in: root)
    }
}

final class RevisionStrategy: GitBranchActionStrategy {
    private let action: RevisionAction

    init(action: RevisionAction) {
        self.action = action
    }

    var successMessage: String { action.operation.rawValue + " succeeded" }
    var failureTitle: String { action.operation.rawValue + " stopped" }
    var returnsToHistory: Bool { action.operation != .tag && pushDestination == nil }
    var canPauseForConflicts: Bool { [.rebase, .merge, .cherryPick, .revert].contains(action.operation) }

    var pushDestination: String? {
        if action.operation == .publish { return action.remoteName + "/" + action.name }
        return action.operation.pushes ? action.target.name : nil
    }

    func run(in root: URL) async throws {
        try await action.run(in: root)
    }
}

final class SwitchBranchStrategy: GitCommandStrategy {
    private let name: String

    init(name: String) {
        self.name = name
    }

    var successMessage: String { "Switched to \(name)" }
    let failureTitle = "Couldn’t switch branches"
    var arguments: [String] { ["switch", "--no-guess", "--", name] }
}

final class ReplaySwitchStrategy: GitBranchActionStrategy {
    private let branch: String
    private let expectedHead: String
    private let target: String

    init(branch: String, expectedHead: String, target: String) {
        self.branch = branch
        self.expectedHead = expectedHead
        self.target = target
    }

    var successMessage: String { "Switched to \(target)" }
    let failureTitle = "Couldn’t switch branches"

    func run(in root: URL) async throws {
        let state = try await GitRepository.read(at: root)
        guard state.branch == branch, state.headID == expectedHead, state.integration == nil else {
            throw RepositoryReadError.commandFailed("The branch changed. Refresh before switching.")
        }
        try await SwitchBranchStrategy(name: target).run(in: root)
    }
}

final class CreateAndSwitchStrategy: GitCommandStrategy {
    private let name: String
    private let start: RepositoryReference

    init(name: String, start: RepositoryReference) {
        self.name = name
        self.start = start
    }

    var successMessage: String { "Created branch “\(name)”" }
    let failureTitle = "Couldn’t create branch"
    var arguments: [String] { ["switch", "-c", name, "--", start.commitID] }
}

final class TrackBranchStrategy: GitCommandStrategy {
    private let name: String
    private let remote: RepositoryReference

    init(name: String, remote: RepositoryReference) {
        self.name = name
        self.remote = remote
    }

    var successMessage: String { "Created branch “\(name)”" }
    let failureTitle = "Couldn’t create branch"
    var arguments: [String] { ["switch", "--track", "-c", name, "--", remote.id] }
}

final class DeleteBranchStrategy: GitBranchActionStrategy {
    private let deletion: BranchDeletion
    private let forceLocal: Bool

    init(deletion: BranchDeletion, forceLocal: Bool) {
        self.deletion = deletion
        self.forceLocal = forceLocal
    }

    let successMessage = "Deleted branch"
    let failureTitle = "Couldn’t finish branch deletion"

    func run(in root: URL) async throws {
        try await deletion.run(in: root, forceLocal: forceLocal)
    }
}

final class StashChangesStrategy: GitCommandStrategy {
    let successMessage = "Stash succeeded"
    let failureTitle = "Couldn’t stash changes"
    let arguments = ["stash", "push", "--include-untracked"]
}

final class StashEntryStrategy: GitBranchActionStrategy {
    private let action: StashEntryAction
    private let stash: GitStash

    init(action: StashEntryAction, stash: GitStash) {
        self.action = action
        self.stash = stash
    }

    let returnsToHistory = false

    var successMessage: String {
        switch action {
        case .apply: "Applied stash"
        case .pop: "Popped stash"
        case .delete: "Deleted stash"
        }
    }

    var failureTitle: String {
        switch action {
        case .apply: "Couldn’t apply stash"
        case .pop: "Couldn’t pop stash"
        case .delete: "Couldn’t delete stash"
        }
    }

    func run(in root: URL) async throws {
        try await action.run(on: stash, in: root)
    }
}

final class WorktreeStrategy: GitBranchActionStrategy {
    private let action: WorktreeAction

    init(action: WorktreeAction) {
        self.action = action
    }

    let returnsToHistory = false

    var successMessage: String {
        switch action {
        case .stage: "Staged changes"
        case .unstage: "Unstaged changes"
        case .discardUnstaged: "Discarded changes"
        case .commit(_, _, .some): "Committed and pushed changes"
        case .commit: "Commit succeeded"
        }
    }

    var failureTitle: String {
        switch action {
        case .stage: "Couldn’t stage changes"
        case .unstage: "Couldn’t unstage changes"
        case .discardUnstaged: "Couldn’t discard changes"
        case .commit: "Commit failed"
        }
    }

    var pushDestination: String? {
        guard case .commit(_, _, let push?) = action else { return nil }
        switch push.route {
        case .publish(let remote, _, _): return remote + "/" + push.branch
        case .upstream(let target): return target.displayName
        }
    }

    func run(in root: URL) async throws {
        try await action.run(in: root)
    }
}

final class ResolveConflictStrategy: GitBranchActionStrategy {
    private let conflict: GitConflict
    private let resolution: ConflictResolution

    init(conflict: GitConflict, resolution: ConflictResolution) {
        self.conflict = conflict
        self.resolution = resolution
    }

    let successMessage = "Staged conflict resolution"
    let failureTitle = "Couldn’t stage conflict resolution"
    let returnsToHistory = false

    func run(in root: URL) async throws {
        try await conflict.apply(resolution, in: root)
    }
}

final class ContinueIntegrationStrategy: GitCommandStrategy {
    private let integration: GitIntegration

    init(integration: GitIntegration) {
        self.integration = integration
    }

    var successMessage: String { "Continued " + integration.rawValue }
    var failureTitle: String { "Couldn’t continue " + integration.rawValue }
    var arguments: [String] { ["-c", "core.editor=/usr/bin/true", integration.gitCommand, "--continue"] }
    let canPauseForConflicts = true
}

final class SkipIntegrationStrategy: GitCommandStrategy {
    private let integration: GitIntegration

    init(integration: GitIntegration) {
        self.integration = integration
    }

    let successMessage = "Skipped commit"
    let failureTitle = "Couldn’t skip commit"
    var arguments: [String] { [integration.gitCommand, "--skip"] }
    let canPauseForConflicts = true
}

final class AbortIntegrationStrategy: GitCommandStrategy {
    private let integration: GitIntegration

    init(integration: GitIntegration) {
        self.integration = integration
    }

    var successMessage: String { "Aborted " + integration.rawValue }
    var failureTitle: String { "Couldn’t abort " + integration.rawValue }
    var arguments: [String] { [integration.gitCommand, "--abort"] }
}
