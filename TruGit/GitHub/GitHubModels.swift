import Foundation

struct GitHubRepository: Hashable, Identifiable, Sendable {
    let owner: String
    let name: String
    var id: String { owner + "/" + name }
    var endpoint: [String] { ["repos", owner, name] }

    init?(remoteURL: String) {
        let value = remoteURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let path: String
        if let url = URLComponents(string: value), url.host?.lowercased() == "github.com",
           ["https", "http", "ssh", "git"].contains(url.scheme?.lowercased() ?? "") {
            path = url.path
        } else if value.lowercased().hasPrefix("git@github.com:") {
            path = String(value.dropFirst("git@github.com:".count))
        } else { return nil }
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count == 2 else { return nil }
        let repo = parts[1].hasSuffix(".git") ? String(parts[1].dropLast(4)) : parts[1]
        let valid = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._")
        guard [parts[0], repo].allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && $0.unicodeScalars.allSatisfy(valid.contains) }) else { return nil }
        owner = parts[0]
        name = repo
    }

    static func destinations(in root: URL, remotes: [String]) async throws -> [Self] {
        var result: [Self] = []
        for remote in remotes {
            let data = try await GitRepository.git(["remote", "get-url", "--", remote], in: root)
            if let repo = Self(remoteURL: String(decoding: data, as: UTF8.self)), !result.contains(repo) {
                if remote == "origin" { result.insert(repo, at: 0) } else { result.append(repo) }
            }
        }
        return result
    }

    static func fetchRemoteNames(in root: URL) async -> Set<String> {
        guard let listing = try? await GitRepository.git(["remote", "-v"], in: root) else { return [] }
        let lines = String(decoding: listing, as: UTF8.self).split(separator: "\n")
        return Set(lines.compactMap { line in
            let fields = line.split(separator: "\t", maxSplits: 1)
            guard fields.count == 2 else { return nil }
            let details = fields[1].split(separator: " ", maxSplits: 2)
            guard details.count >= 2, details[1] == "(fetch)", Self(remoteURL: String(details[0])) != nil else { return nil }
            return String(fields[0])
        })
    }
}

struct GitHubUser: Decodable, Sendable { let login: String }

struct PullRequestLink {
    let id = UUID()
    let repository: GitHubRepository
    let number: Int

    init(repository: GitHubRepository, number: Int) {
        self.repository = repository
        self.number = number
    }

    init?(_ text: String) {
        guard let url = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", url.host?.lowercased() == "github.com",
              url.user == nil, url.password == nil, url.port == nil else { return nil }
        let path = url.path.split(separator: "/")
        guard path.count >= 4, path[2] == "pull", let number = Int(path[3]), number > 0,
              let repository = GitHubRepository(remoteURL: "https://github.com/\(path[0])/\(path[1])") else { return nil }
        self.init(repository: repository, number: number)
    }
}

enum PullRequestStatus: String {
    case open = "Open", draft = "Draft", closed = "Closed", merged = "Merged"

    init(state: String, draft: Bool?, mergedAt: String?) {
        if mergedAt != nil { self = .merged }
        else if state == "closed" { self = .closed }
        else { self = draft == true ? .draft : .open }
    }
}

enum PullRequestOrder: String, CaseIterable, Equatable {
    case updated, created

    var title: String { self == .updated ? "Recently updated" : "Newest opened" }
}

struct PullRequestSummary: Decodable, Identifiable, Sendable {
    // Search responses include the merge date in their pull_request object.
    struct SearchMetadata: Decodable, Sendable { let mergedAt: String? }

    let number: Int
    let title: String
    let user: GitHubUser?
    let createdAt: Date?
    let updatedAt: Date?
    let state: String
    let draft: Bool?
    let mergedAt: String?
    let pullRequest: SearchMetadata?

    var id: Int { number }
    var status: PullRequestStatus { .init(state: state, draft: draft, mergedAt: mergedAt ?? pullRequest?.mergedAt) }
    var author: String { user?.login ?? "Unknown author" }
}

struct PersonalPullReview: Sendable {
    enum Outcome: String, Decodable, Sendable {
        case approved = "APPROVED"
        case changesRequested = "CHANGES_REQUESTED"
        case commented = "COMMENTED"
        case dismissed = "DISMISSED"

        var title: String {
            switch self {
            case .approved: "Approved"
            case .changesRequested: "Changes requested"
            case .commented: "Commented"
            case .dismissed: "Dismissed"
            }
        }
    }

    let outcome: Outcome?
    let requested: Bool
}

enum PullReviewFilter: String, CaseIterable {
    case any, reviewed, approved, changesRequested, commented, dismissed, requested, unreviewed

    var title: String {
        switch self {
        case .any: "Any review status"
        case .reviewed: "Reviewed by me"
        case .approved: "Approved by me"
        case .changesRequested: "Changes requested by me"
        case .commented: "Commented review"
        case .dismissed: "Dismissed review"
        case .requested: "Requested from me"
        case .unreviewed: "No review from me"
        }
    }

    func includes(_ review: PersonalPullReview?) -> Bool {
        guard let review else { return self == .any }
        switch self {
        case .any: return true
        case .reviewed: return review.outcome != nil
        case .approved: return review.outcome == .approved
        case .changesRequested: return review.outcome == .changesRequested
        case .commented: return review.outcome == .commented
        case .dismissed: return review.outcome == .dismissed
        case .requested: return review.requested
        case .unreviewed: return review.outcome == nil
        }
    }
}

struct GitHubPull: Decodable, Identifiable, Sendable {
    struct Branch: Decodable, Sendable {
        struct Repository: Decodable, Sendable { let fullName: String }

        let label: String
        let sha: String
        let ref: String?
        let repo: Repository?

        var refName: String { ref ?? label.split(separator: ":", maxSplits: 1).last.map(String.init) ?? label }

        func displayRef(in repository: String?) -> String {
            repository.map { "\($0):\(refName)" } ?? label
        }
    }
    let number: Int
    let title: String
    let body: String?
    let user: GitHubUser?
    let head: Branch
    let base: Branch
    let mergeable: Bool?
    let rebaseable: Bool?
    let state: String
    let draft: Bool?
    let mergedAt: String?
    let createdAt: Date?
    let updatedAt: Date?
    struct Label: Decodable, Sendable { let name: String }
    struct Milestone: Decodable, Sendable { let title: String }
    struct Team: Decodable, Sendable { let name: String }
    let labels: [Label]?
    let milestone: Milestone?
    let requestedReviewers: [GitHubUser]?
    let requestedTeams: [Team]?
    let changedFiles: Int?
    let htmlUrl: String?
    var id: Int { number }
    var status: PullRequestStatus { .init(state: state, draft: draft, mergedAt: mergedAt) }

    var browserURL: URL? {
        guard let htmlUrl, let url = URL(string: htmlUrl), let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https", parts.host?.lowercased() == "github.com",
              parts.user == nil, parts.password == nil, parts.port == nil else { return nil }
        return url
    }
}

enum PullMergeMethod: String, Sendable {
    case merge, squash, rebase

    var title: String {
        switch self {
        case .merge: "Create a merge commit"
        case .squash: "Squash and merge"
        case .rebase: "Rebase and merge"
        }
    }
}

struct PullMergeTarget: Identifiable, Sendable {
    let pull: GitHubPull
    let access: PullActionPermissions
    var preferredMethod: PullMergeMethod? = nil
    var id: Int { pull.number }
}

struct PullActionPermissions: Sendable {
    enum Role: String, Decodable, Sendable {
        case admin = "ADMIN", maintain = "MAINTAIN", write = "WRITE", triage = "TRIAGE", read = "READ"
    }

    let role: Role?
    let canClose: Bool
    let isAuthor: Bool
    let mergeMethods: [PullMergeMethod]
    let mergeState: String?

    func methods(for pull: GitHubPull) -> [PullMergeMethod] {
        guard pull.state == "open", pull.status == .open,
              role == .write || role == .maintain || role == .admin else { return [] }
        return mergeMethods.filter { $0 != .rebase || pull.rebaseable != false }
    }

    func mergeBlocker(for pull: GitHubPull) -> String? {
        if pull.mergeable == false || mergeState == "DIRTY" {
            return "Resolve the merge conflicts before merging."
        }
        switch mergeState {
        case "CLEAN", "HAS_HOOKS", "UNSTABLE", "BEHIND": return nil
        case "BLOCKED": return "GitHub is blocking this merge. Check required reviews, checks and branch rules."
        case "DRAFT": return "Mark this pull request ready for review before merging."
        default: return "GitHub hasn’t confirmed merge readiness yet. Refresh the pull request and try again."
        }
    }

    func reviewDecisions(for pull: GitHubPull) -> [ReviewDecision] {
        guard pull.state == "open", role != nil else { return [] }
        if isAuthor || pull.status == .draft { return [.comment] }
        return ReviewDecision.allCases
    }
}

struct PullActivity: Decodable, Identifiable, Sendable {
    let id: Int
    let user: GitHubUser?
    let body: String?
    let state: String?
    let path: String?
    let line: Int?
    let inReplyToId: Int?
    let originalLine: Int?
    let diffHunk: String?
    let createdAt: Date?
    let submittedAt: Date?
    let authorAssociation: String?
    var date: Date? { submittedAt ?? createdAt }
    var key: String {
        let kind = path != nil ? "inline" : state == nil ? "comment" : "review"
        return "\(kind)-\(id)"
    }
    var title: String {
        switch state {
        case "APPROVED": "approved"
        case "CHANGES_REQUESTED": "requested changes"
        case "DISMISSED": "review dismissed"
        case "COMMENTED": "reviewed"
        default: path == nil ? "commented" : "commented on code"
        }
    }

    func precedes(_ other: Self) -> Bool {
        (date ?? .distantPast, id) < (other.date ?? .distantPast, other.id)
    }
}

struct PullConversation: Sendable {
    struct Thread: Identifiable, Sendable {
        let entry: PullActivity
        let replies: [PullActivity]
        var id: String { entry.key }
    }

    // Fold the entire activity list once when building the conversation, not
    // on every inspector update (including while typing a reviewer name).
    let decisions: [String: PersonalPullReview.Outcome]

    init(threads: [Thread]) {
        self.threads = threads
        var latest = [String: PersonalPullReview.Outcome]()
        for thread in threads {
            let entry = thread.entry
            guard let login = entry.user?.login, let state = entry.state,
                  let decision = PersonalPullReview.Outcome(rawValue: state) else { continue }
            if decision == .commented, let prior = latest[login],
               prior == .approved || prior == .changesRequested { continue }
            latest[login] = decision
        }
        decisions = latest
    }

    let threads: [Thread]

    func includingSubmittedReviews(_ reviews: [PullActivity]) -> Self {
        guard !reviews.isEmpty else { return self }
        let existing = Set(threads.map(\.id))
        var updated = threads
        for review in reviews.sorted(by: { $0.precedes($1) }) where !existing.contains(review.key) {
            let index = updated.firstIndex { review.precedes($0.entry) } ?? updated.endIndex
            updated.insert(Thread(entry: review, replies: []), at: index)
        }
        return Self(threads: updated)
    }

    nonisolated static func build(from activity: [PullActivity]) async -> Self {
        var seen = Set<String>()
        let unique = activity.filter { seen.insert($0.key).inserted }
        let inlineRoots = Set(unique.filter { $0.path != nil && $0.inReplyToId == nil }.map(\.id))
        var replies: [Int: [PullActivity]] = [:]
        var roots: [PullActivity] = []
        for entry in unique {
            if let parent = entry.inReplyToId, inlineRoots.contains(parent) {
                replies[parent, default: []].append(entry)
            } else {
                roots.append(entry)
            }
        }
        return Self(threads: roots.map { entry in
            Thread(entry: entry, replies: entry.path == nil ? [] : replies[entry.id] ?? [])
        })
    }
}

struct PullFile: Decodable, Identifiable, Sendable {
    let filename: String
    let sha: String
    let status: String
    let previousFilename: String?
    let additions: Int
    let deletions: Int
    let patch: String?
    var id: String { filename }
}

enum ReviewDecision: String, CaseIterable {
    case comment = "COMMENT", approve = "APPROVE", changes = "REQUEST_CHANGES"

    var icon: String {
        switch self {
        case .comment: "bubble.left"
        case .approve: "checkmark.circle"
        case .changes: "exclamationmark.bubble"
        }
    }

    var title: String {
        switch self {
        case .comment: "Comment"
        case .approve: "Approve"
        case .changes: "Request changes"
        }
    }
}
