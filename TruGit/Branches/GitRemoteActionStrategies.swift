import Foundation

final class FetchRemotesStrategy: GitCommandStrategy {
    let successMessage = "Fetch succeeded"
    let failureTitle = "Fetch failed"
    let returnsToHistory = false
    let arguments = ["fetch", "--all"]
}

final class PublishBranchStrategy: GitBranchActionStrategy {
    private let branch: RepositoryReference
    private let remote: String
    private let newURL: String?

    init(branch: RepositoryReference, remote: String, newURL: String?) {
        self.branch = branch
        self.remote = remote
        self.newURL = newURL
    }

    var successMessage: String { "Published \(branch.name) to \(remote)" }
    let failureTitle = "Push failed"
    var pushDestination: String? { remote + "/" + branch.name }

    func run(in root: URL) async throws {
        guard branch.pushUpstream == nil, try await GitIntegration.read(in: root) == nil else {
            throw RepositoryReadError.commandFailed("The branch state changed. Review the push again.")
        }
        _ = try await reviewedUpstream(of: branch, in: root)
        let destination = CommitPushDestination(branch: branch.name, route: .publish(remote: remote, newURL: newURL))
        try await destination.configureRemoteIfNeeded(in: root)
        _ = try await GitRepository.git(["remote", "get-url", "--push", "--", remote], in: root)
        _ = try await GitRepository.git(["push", "--set-upstream", "--", remote, branch.id + ":" + branch.id], in: root)
    }
}

final class PushBranchStrategy: GitBranchActionStrategy {
    private let branch: RepositoryReference
    private let expectedRemoteTip: String?

    init(branch: RepositoryReference, expectedRemoteTip: String?) {
        self.branch = branch
        self.expectedRemoteTip = expectedRemoteTip
    }

    var successMessage: String { "Pushed " + (pushDestination ?? branch.name) }
    let failureTitle = "Push failed"
    var pushDestination: String? { branch.upstreamTarget?.displayName }

    func run(in root: URL) async throws {
        guard try await GitIntegration.read(in: root) == nil,
              let upstream = try await reviewedUpstream(of: branch, in: root), upstream.remote != "." else {
            throw RepositoryReadError.commandFailed("The branch state changed. Refresh and try again.")
        }
        try await upstream.forcePush(branch.commitID, expecting: expectedRemoteTip, in: root)
    }
}

final class PullBranchStrategy: GitBranchActionStrategy {
    private let branch: RepositoryReference

    init(branch: RepositoryReference) {
        self.branch = branch
    }

    var successMessage: String { "Pulled changes into \(branch.name)" }
    let failureTitle = "Pull failed"

    func run(in root: URL) async throws {
        let state = try await GitRepository.read(at: root)
        guard state.branch == branch.name, state.headID == branch.commitID, state.integration == nil,
              let upstream = try await reviewedUpstream(of: branch, in: root) else {
            throw RepositoryReadError.commandFailed("The current branch or its upstream changed. Refresh and try again.")
        }
        _ = try await GitRepository.git(["pull", "--ff-only", "--no-rebase", "--", upstream.remote, upstream.ref], in: root)
    }
}

struct RemoteTag: Hashable, Identifiable, Sendable {
    private static let prefix = RepositoryReference.Kind.tag.prefix

    let id: String
    let objectID: String

    var name: String { String(id.dropFirst(Self.prefix.count)) }

    fileprivate init?(record: Substring) {
        let fields = record.split(separator: "\t")
        guard fields.count == 2, fields[1].hasPrefix(Self.prefix),
              [40, 64].contains(fields[0].utf8.count),
              fields[0].utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        id = String(fields[1])
        objectID = String(fields[0])
    }
}

struct RemoteTagDestination: Hashable, Sendable {
    let remote: String
    private let root: URL
    private let address: String

    var displayAddress: String {
        guard var parts = URLComponents(string: address), parts.user != nil || parts.password != nil else { return address }
        parts.user = nil
        parts.password = nil
        return parts.string ?? remote
    }

    static func configured(for remote: String, in root: URL) async throws -> [Self] {
        let root = root.resolvingSymlinksInPath()
        let data = try await GitRepository.git(["remote", "get-url", "--push", "--all", "--", remote], in: root)
        var seen: Set<Substring> = []
        return String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { address in
            guard seen.insert(address).inserted else { return nil }
            return Self(remote: remote, root: root, address: String(address))
        }
    }

    func tags() async throws -> [RemoteTag] {
        let data = try await gitAtDestination { ["ls-remote", "--tags", "--refs", "--", $0] }
        return try String(decoding: data, as: UTF8.self).split(separator: "\n").map { line in
            guard let tag = RemoteTag(record: line) else { throw RepositoryReadError.invalidOutput }
            return tag
        }
    }

    fileprivate func delete(_ tag: RemoteTag, in root: URL) async throws {
        guard try await Self.configured(for: remote, in: root).contains(self) else {
            throw RepositoryReadError.commandFailed("The remote destination changed. Review the tag again.")
        }
        let lease = "--force-with-lease=" + tag.id + ":" + tag.objectID
        _ = try await gitAtDestination { ["push", "--no-follow-tags", lease, "--", $0, ":" + tag.id] }
    }

    private func gitAtDestination(_ arguments: (String) -> [String]) async throws -> Data {
        // An explicit push URL bypasses pushInsteadOf for this command-only remote.
        let alias = "trugit-tag-" + UUID().uuidString
        let config = ["-c", "remote.\(alias).url=\(address)", "-c", "remote.\(alias).pushurl=\(address)"]
        let resolved = try await git(config + ["ls-remote", "--get-url", "--", alias])
        guard String(decoding: resolved, as: UTF8.self) == address + "\n" else {
            throw RepositoryReadError.commandFailed("Git rewrites this push address again. Review the remote’s push URL configuration.")
        }
        return try await git(config + arguments(alias))
    }

    private func git(_ arguments: [String]) async throws -> Data {
        do {
            return try await GitRepository.git(arguments, in: root)
        } catch RepositoryReadError.commandFailed(let message) {
            throw RepositoryReadError.commandFailed(message.replacingOccurrences(of: address, with: displayAddress))
        }
    }
}

struct RemoteTagDeletion: Sendable {
    let tag: RemoteTag
    let destination: RemoteTagDestination
}

final class DeleteRemoteTagStrategy: GitBranchActionStrategy {
    private let deletion: RemoteTagDeletion

    init(deletion: RemoteTagDeletion) {
        self.deletion = deletion
    }

    var successMessage: String { "Deleted tag “\(deletion.tag.name)” from \(deletion.destination.remote)" }
    let failureTitle = "Couldn’t delete remote tag"
    var pushDestination: String? { deletion.destination.remote }

    func run(in root: URL) async throws {
        try await deletion.destination.delete(deletion.tag, in: root)
    }
}

/// Validate the selected ref independently of the worktree's checked-out branch.
private func reviewedUpstream(of branch: RepositoryReference, in root: URL) async throws -> RemoteBranchTarget? {
    let format = "--format=%(refname)%00%(objectname)%00%(upstream)%00%(upstream:remotename)%00%(upstream:remoteref)"
    let data = try await GitRepository.git(["for-each-ref", format, branch.id], in: root)
    let fields = data.dropLast().split(separator: 0, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
    guard fields.count == 5, branch.kind == .local, fields[0] == branch.id, fields[1] == branch.commitID,
          fields[2] == (branch.upstreamID ?? "") else {
        throw RepositoryReadError.commandFailed("The branch or its upstream changed. Refresh and try again.")
    }
    guard branch.upstreamID != nil else { return nil }
    guard !fields[3].isEmpty, fields[4].hasPrefix("refs/heads/") else {
        throw RepositoryReadError.commandFailed("The upstream does not identify a destination branch.")
    }
    let upstream = RemoteBranchTarget(remote: fields[3], ref: fields[4])
    guard upstream == branch.upstreamTarget else {
        throw RepositoryReadError.commandFailed("The remote destination changed. Review the branch again.")
    }
    return upstream
}
