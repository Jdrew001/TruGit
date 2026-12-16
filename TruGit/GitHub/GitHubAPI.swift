import Foundation

struct GitHubFailure: LocalizedError {
    let message: String
    let statusCode: Int?
    let retryAt: Date?
    init(_ message: String, statusCode: Int? = nil, retryAt: Date? = nil) {
        self.message = message
        self.statusCode = statusCode
        self.retryAt = retryAt
    }
    var errorDescription: String? { message }
}

private final class NoGitHubRedirect: NSObject, URLSessionTaskDelegate {
    static let shared = NoGitHubRedirect()
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct GitHubAPI: Sendable {
    private enum Method: String { case get = "GET", post = "POST", patch = "PATCH", put = "PUT" }

    static let baseURL = URL(string: "https://api.github.com")!
    private let token: String
    private let session: URLSession

    init(token: String, session: URLSession = URLSession(configuration: .ephemeral)) {
        self.token = token
        self.session = session
    }

    private func request(_ path: [String], query: [URLQueryItem] = [], method: Method = .get,
                         body: Data? = nil, cachePolicy: URLRequest.CachePolicy = .useProtocolCachePolicy) async throws -> (Data, HTTPURLResponse) {
        let url = path.reduce(Self.baseURL) { $0.appendingPathComponent($1) }.appending(queryItems: query)
        var request = URLRequest(url: url, cachePolicy: cachePolicy)
        if body == nil { request.timeoutInterval = 30 }
        request.httpMethod = method.rawValue
        request.httpBody = body
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2026-03-10", forHTTPHeaderField: "X-GitHub-Api-Version")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await session.data(for: request, delegate: NoGitHubRedirect.shared)
        guard let http = response as? HTTPURLResponse else { throw GitHubFailure("Invalid GitHub response.") }
        guard (200..<300).contains(http.statusCode) else {
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            var message = json?["message"] as? String ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            if let errors = json?["errors"] as? [[String: Any]] {
                let details = errors.compactMap { $0["message"] as? String }.joined(separator: "\n")
                if !details.isEmpty { message += "\n" + details }
            }
            if http.statusCode == 401 { message += "\nReconnect your account in GitHub settings." }
            if [403, 404].contains(http.statusCode) { message += "\nCheck the token’s repository access and organization approval." }
            let limited = http.statusCode == 429 || message.localizedCaseInsensitiveContains("rate limit")
            throw GitHubFailure("GitHub returned \(http.statusCode). " + message.replacingOccurrences(of: token, with: "••••"),
                                statusCode: http.statusCode, retryAt: retryDate(http, limited: limited))
        }
        return (data, http)
    }

    private func retryDate(_ response: HTTPURLResponse, limited: Bool) -> Date? {
        if let seconds = response.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init) {
            return Date.now.addingTimeInterval(max(1, seconds))
        }
        if response.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0",
           let reset = response.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap(TimeInterval.init) {
            return Date(timeIntervalSince1970: reset + 1)
        }
        return limited ? Date.now.addingTimeInterval(120) : nil
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: data)
    }

    private func all<T: Decodable>(_ path: [String]) async throws -> [T] {
        var result: [T] = []
        var page = 1
        while true {
            try Task.checkCancellation()
            let (data, response) = try await request(path, query: [.init(name: "per_page", value: "100"), .init(name: "page", value: String(page))])
            let items: [T] = try decode(data)
            result.append(contentsOf: items)
            guard !items.isEmpty, response.value(forHTTPHeaderField: "Link")?.contains("rel=\"next\"") == true else { return result }
            page += 1
        }
    }

    func user() async throws -> GitHubUser { try decode(await request(["user"]).0) }

    struct Page { let items: [PullRequestSummary]; let more: Bool }

    func pulls(_ repo: GitHubRepository, state: String, order: PullRequestOrder, search: String, page: Int) async throws -> Page {
        let paging: [URLQueryItem] = [.init(name: "sort", value: order.rawValue),
                                      .init(name: "per_page", value: "50"), .init(name: "page", value: String(page))]
        if search.isEmpty {
            let (data, response) = try await request(repo.endpoint + ["pulls"], query: paging + [
                .init(name: "state", value: state), .init(name: "direction", value: "desc"),
            ])
            return try Page(items: decode(data), more: hasNextPage(response))
        }
        if search.hasPrefix("#"), let number = Int(search.dropFirst()), number > 0 {
            return try await findPull(repo, state: state, number: number)
        }
        return try await searchPulls(repo, state: state, search: search, paging: paging)
    }

    private func findPull(_ repo: GitHubRepository, state: String, number: Int) async throws -> Page {
        do {
            let item: PullRequestSummary = try decode(await request(repo.endpoint + ["pulls", String(number)]).0)
            return Page(items: item.state == state ? [item] : [], more: false)
        } catch let error as GitHubFailure where error.statusCode == 404 {
            return Page(items: [], more: false)
        }
    }

    private func searchPulls(_ repo: GitHubRepository, state: String, search: String, paging: [URLQueryItem]) async throws -> Page {
        struct Results: Decodable { let items: [PullRequestSummary] }
        let author = search.dropFirst()
        let terms: String
        if search.hasPrefix("@"), !author.isEmpty, author.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) {
            terms = "author:" + author
        } else {
            // Quote each word so punctuation in a title cannot introduce search qualifiers.
            let words = search.split { !$0.isLetter && !$0.isNumber && $0 != "-" && $0 != "_" }
            guard !words.isEmpty else { return Page(items: [], more: false) }
            terms = words.map { "\"\($0)\"" }.joined(separator: " ") + " in:title"
        }
        let query = "repo:\(repo.id) is:pr is:\(state) " + terms
        let (data, response) = try await request(["search", "issues"], query: paging + [
            .init(name: "q", value: query), .init(name: "order", value: "desc"),
        ])
        let result: Results = try decode(data)
        return Page(items: result.items, more: hasNextPage(response))
    }

    private func hasNextPage(_ response: HTTPURLResponse) -> Bool {
        response.value(forHTTPHeaderField: "Link")?.contains("rel=\"next\"") == true
    }

    func pull(_ repo: GitHubRepository, _ number: Int) async throws -> GitHubPull {
        try decode(await request(repo.endpoint + ["pulls", String(number)]).0)
    }

    func personalReviews(_ repo: GitHubRepository, numbers: [Int], login: String) async throws -> [Int: PersonalPullReview] {
        guard !numbers.isEmpty else { return [:] }

        // Query the connected account's reviews in one request per inbox page.
        let fields = numbers.map { number in
            """
            pr\(number): pullRequest(number: \(number)) {
                submitted: reviews(author: $login, states: [APPROVED, CHANGES_REQUESTED, COMMENTED, DISMISSED], last: 1) {
                    nodes { state }
                }
                decision: reviews(author: $login, states: [APPROVED, CHANGES_REQUESTED, DISMISSED], last: 1) {
                    nodes { state }
                }
                viewerLatestReviewRequest { id }
            }
            """
        }.joined(separator: "\n")
        let query = """
            query TruGitPersonalReviews($owner: String!, $repo: String!, $login: String!) {
                repository(owner: $owner, name: $repo) {
                    \(fields)
                }
            }
            """
        let payload = GraphQLQuery(query: query, variables: ["owner": repo.owner, "repo": repo.name, "login": login])
        let (data, _) = try await request(["graphql"], method: .post, body: JSONEncoder().encode(payload))
        let response: ReviewResponse = try decode(data)
        guard response.errors?.isEmpty != false, let pulls = response.data?.repository else {
            throw GitHubFailure("GitHub couldn't load your review status.")
        }

        var statuses: [Int: PersonalPullReview] = [:]
        for number in numbers {
            if let pull = pulls["pr\(number)"] ?? nil, let review = pull.review {
                statuses[number] = review
            }
        }
        return statuses
    }

    private struct GraphQLQuery: Encodable {
        let query: String
        let variables: [String: String]
    }

    enum PullInterest: String, CaseIterable, Sendable {
        case assignments, reviews

        var qualifier: String { self == .assignments ? "assignee:@me" : "user-review-requested:@me" }
    }

    struct MonitoredPull: Decodable, Sendable {
        struct ReviewRequest: Decodable, Sendable { let id: String }
        let number: Int
        let title: String
        let viewerLatestReviewRequest: ReviewRequest?
    }

    struct PullSnapshot: Sendable {
        var openCount = 0
        var matches: [PullInterest: [MonitoredPull]] = [:]
    }

    private struct MonitorResponse: Decodable {
        struct Failure: Decodable { let type: String? }
        struct Results: Decodable {
            struct Repository: Decodable {
                struct Pulls: Decodable { let totalCount: Int }
                let pullRequests: Pulls
            }
            struct Search: Decodable {
                struct Page: Decodable { let hasNextPage: Bool; let endCursor: String? }
                let issueCount: Int
                let nodes: [MonitoredPull]
                let pageInfo: Page?
            }
            let repository: Repository?
            let assignments: Search?
            let reviews: Search?
        }
        let data: Results?
        let errors: [Failure]?
    }

    // The badge reflects the whole repository. Only request search results for enabled alerts.
    func pullSnapshot(_ repo: GitHubRepository, interests: Set<PullInterest>) async throws -> PullSnapshot {
        var result = PullSnapshot()
        var pending = interests
        var cursors: [PullInterest: String] = [:]
        repeat {
            try Task.checkCancellation()
            var variables = ["owner": repo.owner, "repo": repo.name]
            var arguments = ["$owner: String!", "$repo: String!"]
            var fields = ["repository(owner: $owner, name: $repo) { pullRequests(states: [OPEN], first: 1) { totalCount } }"]
            for interest in PullInterest.allCases where pending.contains(interest) {
                let name = interest.rawValue
                variables[name] = "repo:\(repo.id) is:pr is:open \(interest.qualifier)"
                variables[name + "After"] = cursors[interest]
                arguments += ["$\(name): String!", "$\(name)After: String"]
                let review = interest == .reviews ? "viewerLatestReviewRequest { id }" : ""
                fields.append("""
                    \(name): search(type: ISSUE, query: $\(name), first: 100, after: $\(name)After) {
                        issueCount pageInfo { hasNextPage endCursor }
                        nodes { ... on PullRequest { number title \(review) } }
                    }
                    """)
            }
            let query = "query TruGitPullMonitor(\(arguments.joined(separator: ", "))) { \(fields.joined(separator: "\n")) }"
            let body = try JSONEncoder().encode(GraphQLQuery(query: query, variables: variables))
            let (data, http) = try await request(["graphql"], method: .post, body: body)
            let response: MonitorResponse = try decode(data)
            let limited = response.errors?.contains { $0.type == "RATE_LIMITED" } == true
            guard !limited, let values = response.data, let repository = values.repository else {
                throw GitHubFailure("GitHub couldn’t update pull requests.", retryAt: retryDate(http, limited: limited))
            }
            result.openCount = repository.pullRequests.totalCount
            if response.errors?.isEmpty == false { return PullSnapshot(openCount: result.openCount) }
            // Never treat a partial search as removals and then notify again on the next poll.
            for interest in pending {
                guard let search = interest == .assignments ? values.assignments : values.reviews,
                      search.issueCount <= 1000 else {
                    result.matches[interest] = nil
                    pending.remove(interest)
                    continue
                }
                result.matches[interest, default: []] += search.nodes
                if search.pageInfo?.hasNextPage == true, let cursor = search.pageInfo?.endCursor,
                   !search.nodes.isEmpty, cursor != cursors[interest], result.matches[interest, default: []].count < 1000 {
                    cursors[interest] = cursor
                } else {
                    let unique = Set(result.matches[interest, default: []].map(\.number))
                    if unique.count != search.issueCount { result.matches[interest] = nil }
                    pending.remove(interest)
                }
            }
        } while !pending.isEmpty
        return result
    }

    private struct ReviewResponse: Decodable {
        struct Repository: Decodable { let repository: [String: Pull?]? }

        struct Pull: Decodable {
            struct Reviews: Decodable {
                struct Node: Decodable { let state: PersonalPullReview.Outcome }
                let nodes: [Node?]?
            }
            struct ReviewRequest: Decodable { let id: String }

            let submitted: Reviews?
            let decision: Reviews?
            let viewerLatestReviewRequest: ReviewRequest?

            var review: PersonalPullReview? {
                guard let submitted = submitted?.nodes, let decision = decision?.nodes,
                      submitted.allSatisfy({ $0 != nil }), decision.allSatisfy({ $0 != nil }) else { return nil }
                // A later comment does not replace an approval or changes request.
                let outcome = decision.first.flatMap { $0?.state } ?? submitted.first.flatMap { $0?.state }
                return PersonalPullReview(outcome: outcome, requested: viewerLatestReviewRequest != nil)
            }
        }

        struct Failure: Decodable { let message: String }
        let data: Repository?
        let errors: [Failure]?
    }

    func pullActionPermissions(_ repo: GitHubRepository, _ number: Int) async throws -> PullActionPermissions? {
        struct Response: Decodable {
            struct Data: Decodable {
                struct Repository: Decodable {
                    struct Pull: Decodable {
                        let viewerCanClose: Bool
                        let viewerDidAuthor: Bool
                        let mergeStateStatus: String?
                    }
                    let mergeCommitAllowed: Bool?
                    let squashMergeAllowed: Bool?
                    let rebaseMergeAllowed: Bool?
                    let viewerPermission: PullActionPermissions.Role?
                    let pullRequest: Pull?
                }
                let repository: Repository?
            }
            let data: Data?
        }

        let query = """
            query TruGitPullActions($owner: String!, $repo: String!) {
                repository(owner: $owner, name: $repo) {
                    viewerPermission
                    mergeCommitAllowed squashMergeAllowed rebaseMergeAllowed
                    pullRequest(number: \(number)) { viewerCanClose viewerDidAuthor mergeStateStatus }
                }
            }
            """
        let payload = GraphQLQuery(query: query, variables: ["owner": repo.owner, "repo": repo.name])
        let (data, _) = try await request(["graphql"], method: .post, body: JSONEncoder().encode(payload))
        let response: Response = try decode(data)
        guard let repository = response.data?.repository,
              let pull = repository.pullRequest else { return nil }
        var methods: [PullMergeMethod] = []
        if repository.mergeCommitAllowed == true { methods.append(.merge) }
        if repository.squashMergeAllowed == true { methods.append(.squash) }
        if repository.rebaseMergeAllowed == true { methods.append(.rebase) }
        return PullActionPermissions(role: repository.viewerPermission, canClose: pull.viewerCanClose,
                                     isAuthor: pull.viewerDidAuthor, mergeMethods: methods, mergeState: pull.mergeStateStatus)
    }

    func mergePull(_ repo: GitHubRepository, target: PullMergeTarget, method: PullMergeMethod) async throws {
        let reviewed = target.pull
        let permissions = try await pullActionPermissions(repo, reviewed.number)
        let latest = try await pull(repo, reviewed.number)
        guard latest.number == reviewed.number, latest.state == "open", latest.status == .open,
              !reviewed.head.sha.isEmpty, latest.head.sha == reviewed.head.sha, latest.base.sha == reviewed.base.sha,
              latest.base.refName == reviewed.base.refName, latest.head.refName == reviewed.head.refName else {
            throw GitHubFailure("The pull request changed. Refresh and review the latest changes before merging.")
        }
        guard let permissions, permissions.methods(for: latest).contains(method) else {
            throw GitHubFailure("GitHub no longer allows this merge method for your account and pull request.")
        }
        if let blocker = permissions.mergeBlocker(for: latest) { throw GitHubFailure(blocker) }
        if permissions.mergeState != target.access.mergeState, permissions.mergeState != "CLEAN" {
            throw GitHubFailure("The merge status changed. Refresh and check the latest status before merging.")
        }
        try Task.checkCancellation()
        // GitHub checks this SHA atomically even if a push lands after our refresh.
        let body = try JSONEncoder().encode(["sha": reviewed.head.sha, "merge_method": method.rawValue])
        let data: Data
        do {
            (data, _) = try await request(repo.endpoint + ["pulls", String(reviewed.number), "merge"], method: .put, body: body)
        } catch let error as GitHubFailure where error.statusCode == 403 {
            throw GitHubFailure(error.message + "\nMerging with a fine-grained token requires Contents read and write access.", statusCode: 403)
        } catch let error as GitHubFailure where error.statusCode == 409 {
            throw GitHubFailure("The pull request changed. Refresh and review the latest changes before merging.", statusCode: 409)
        }
        struct MergeResponse: Decodable { let merged: Bool }
        let response: MergeResponse? = try? decode(data)
        guard response?.merged == true else {
            throw GitHubFailure("GitHub did not confirm the merge. Refresh the pull request to check its status.")
        }
    }

    func closePull(_ repo: GitHubRepository, _ number: Int) async throws -> GitHubPull {
        guard try await pullActionPermissions(repo, number)?.canClose == true else {
            throw GitHubFailure("GitHub did not confirm that you can close this pull request.")
        }
        try Task.checkCancellation()
        let body = try JSONEncoder().encode(["state": "closed"])
        let (data, _) = try await request(repo.endpoint + ["pulls", String(number)], method: .patch, body: body)
        let pull: GitHubPull = try decode(data)
        guard pull.number == number, pull.state == "closed" else {
            throw GitHubFailure("GitHub did not confirm that this pull request closed. Refresh and check its status.")
        }
        return pull
    }

    func activity(_ repo: GitHubRepository, _ number: Int) async throws -> [PullActivity] {
        let path = repo.endpoint + ["pulls", String(number)]
        async let conversation: [PullActivity] = all(repo.endpoint + ["issues", String(number), "comments"])
        async let reviews: [PullActivity] = all(path + ["reviews"])
        async let inline: [PullActivity] = all(path + ["comments"])
        let entries = try await conversation + reviews + inline
        return entries.sorted { $0.precedes($1) }
    }

    func files(_ repo: GitHubRepository, _ number: Int) async throws -> [PullFile] {
        try await all(repo.endpoint + ["pulls", String(number), "files"])
    }

    func defaultBranch(_ repo: GitHubRepository) async throws -> String {
        struct Info: Decodable { let defaultBranch: String }
        let info: Info = try decode(await request(repo.endpoint).0)
        return info.defaultBranch
    }

    func branches(_ repo: GitHubRepository) async throws -> [String] {
        struct Branch: Decodable { let name: String }
        let branches: [Branch] = try await all(repo.endpoint + ["branches"])
        return branches.map(\.name)
    }

    func create(in baseRepo: GitHubRepository, base: String, from headRepo: GitHubRepository, head: String,
                title: String, body: String) async throws -> GitHubPull {
        var fields = ["base": base, "head": head, "title": title, "body": body]
        if baseRepo != headRepo {
            fields["head"] = headRepo.owner + ":" + head
            fields["head_repo"] = headRepo.name
        }
        return try decode(await request(baseRepo.endpoint + ["pulls"], method: .post, body: JSONEncoder().encode(fields)).0)
    }

    func createIssue(in repo: GitHubRepository, title: String, body: String, label: String) async throws -> Int {
        struct NewIssue: Encodable {
            let title: String
            let body: String
            let labels: [String]
        }
        struct CreatedIssue: Decodable { let number: Int }

        let issue = NewIssue(title: title, body: body, labels: [label])
        let (data, _) = try await request(repo.endpoint + ["issues"], method: .post, body: JSONEncoder().encode(issue))
        let created: CreatedIssue = try decode(data)
        return created.number
    }

    func comment(_ body: String, repo: GitHubRepository, number: Int, replyingTo: Int? = nil) async throws {
        let path = replyingTo.map { ["pulls", String(number), "comments", String($0), "replies"] }
            ?? ["issues", String(number), "comments"]
        _ = try await request(repo.endpoint + path, method: .post, body: JSONEncoder().encode(["body": body]))
    }

    func review(_ decision: ReviewDecision, body: String, repo: GitHubRepository, pull: GitHubPull) async throws -> PullActivity? {
        let permissions = try await pullActionPermissions(repo, pull.number)
        let latest = try await self.pull(repo, pull.number)
        guard latest.state == "open", latest.head.sha == pull.head.sha, latest.base.sha == pull.base.sha else {
            throw GitHubFailure("The pull request changed. Refresh and review the latest changes before submitting.")
        }
        guard permissions?.reviewDecisions(for: latest).contains(decision) == true else {
            throw GitHubFailure("GitHub did not confirm that you can submit this review.")
        }
        try Task.checkCancellation()
        let fields = ["event": decision.rawValue, "body": body, "commit_id": pull.head.sha]
        let (data, _) = try await request(repo.endpoint + ["pulls", String(pull.number), "reviews"],
                                          method: .post, body: JSONEncoder().encode(fields))
        // GitHub accepted the submission even if its response cannot be shown before the refresh.
        return try? decode(data)
    }
}

extension GitHubAPI {
    struct Check: Decodable, Identifiable, Sendable {
        struct Output: Decodable, Sendable { let title: String?; let summary: String? }
        struct App: Decodable, Sendable { let name: String }
        let id: Int
        let name: String?
        let app: App?
        let status: String?
        let conclusion: String?
        let output: Output?
        let startedAt: Date?
        let completedAt: Date?
        // Legacy commit statuses use context/state instead of name/conclusion.
        let context: String?
        let state: String?
        let description: String?

        // GitHub creates a new status ID when a legacy context changes state.
        var key: String { context.map { "status-" + $0 } ?? "run-" + String(id) }
        var result: String { conclusion ?? state ?? status ?? "unknown" }
        var pending: Bool { ["queued", "requested", "waiting", "pending", "in_progress"].contains(result) }
        var passed: Bool { ["success", "neutral", "skipped"].contains(result) }
        var failed: Bool {
            ["failure", "error", "timed_out", "cancelled", "action_required", "stale", "startup_failure"].contains(result)
        }
        var duration: String? {
            guard let startedAt, let completedAt else { return nil }
            let seconds = max(0, Int(completedAt.timeIntervalSince(startedAt)))
            return seconds < 60 ? "\(seconds)s" : "\(seconds / 60)m " + String(format: "%02ds", seconds % 60)
        }
    }

    func checks(_ repo: GitHubRepository, sha: String) async throws -> [Check] {
        struct Page: Decodable { let checkRuns: [Check]?; let statuses: [Check]? }
        func fetch(_ endpoint: String) async throws -> [Check] {
            var checks: [Check] = []
            var page = 1
            while true {
                try Task.checkCancellation()
                let (data, response) = try await request(repo.endpoint + ["commits", sha, endpoint],
                    query: [.init(name: "per_page", value: "100"), .init(name: "page", value: String(page))],
                    cachePolicy: .reloadIgnoringLocalCacheData)
                let result: Page = try decode(data)
                guard let items = result.checkRuns ?? result.statuses else { throw GitHubFailure("Missing check results.") }
                checks += items
                guard !items.isEmpty, hasNextPage(response) else { return checks }
                page += 1
            }
        }
        async let runs = fetch("check-runs")
        async let statuses = fetch("status")
        return try await runs + statuses
    }

    func requestReviewer(_ login: String, repo: GitHubRepository, number: Int) async throws {
        let payload = try JSONEncoder().encode(["reviewers": [login]])
        _ = try await request(repo.endpoint + ["pulls", String(number), "requested_reviewers"], method: .post, body: payload)
    }
}
