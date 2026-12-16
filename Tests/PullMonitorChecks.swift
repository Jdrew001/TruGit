import Foundation

// Run from the repo root using the macOS command below.
// swiftc -swift-version 6 -DTRUGIT_E2E TruGit/GitHub/{GitHubAPI,GitHubModels,PullMonitor}.swift Tests/E2E/Support/GitHubFixtureProtocol.swift Tests/PullMonitorChecks.swift -o /tmp/TruGitPullChecks && /tmp/TruGitPullChecks

// Only the tab, local remote lookup and account are stubs. Use the app's GitHub client and E2E transport.
struct RepositoryTab {
    struct Snapshot { let remotes = ["origin"] }
    let snapshot = Snapshot()
    let root: URL
}

enum GitRepository {
    static func git(_ arguments: [String], in root: URL) async throws -> Data {
        Data("git@github.com:example/review.git\n".utf8)
    }
}

@MainActor final class GitHubAccount {
    var generation = UUID()
    var login = "first"
    var client: GitHubAPI? = GitHubFixtureProtocol.api()
}

@main @MainActor
struct PullMonitorChecks {
    static func main() async throws {
        let files = FileManager.default
        let suite = "TruGitPullChecks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let root = files.temporaryDirectory.appending(path: suite)
        let fixture = root.appending(path: "fixture.json")
        let log = root.appending(path: "alerts.jsonl")
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? files.removeItem(at: root)
        }
        setenv("TRUGIT_PULL_FIXTURE", fixture.path, 1)
        setenv("TRUGIT_PULL_ALERT_LOG", log.path, 1)
        setenv("TRUGIT_PULL_AUTO_OPEN", "1", 1)
        setenv("TRUGIT_PULL_PERMISSION", "allowed", 1)

        let account = GitHubAccount()
        let tabs = [RepositoryTab(root: root), RepositoryTab(root: root.appending(path: "worktree"))]
        let repo = GitHubRepository(remoteURL: "https://github.com/Example/Review")!
        var monitor = PullMonitor(defaults: defaults)
        func start() -> Task<Void, Never> {
            let input = monitor.input(tabs: tabs, account: account)
            return Task { @MainActor [monitor] in await monitor.run(input, account: account) }
        }
        func alerts() -> Int {
            (try? String(contentsOf: log, encoding: .utf8))?.split(separator: "\n").count ?? 0
        }
        func waitUntil(_ expected: () -> Bool, line: UInt = #line) async throws {
            for _ in 0..<300 {
                if expected() { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            fatalError("Timed out waiting for monitor at line \(line)")
        }
        func write(_ count: Int, assignments: [Int] = [], review: String? = nil,
                   partial: Bool = false, status: Int = 200) throws {
            var pages: [String: Any] = [:]
            for cursor in ["1", "more"] {
                let numbers = cursor == "1" ? assignments.prefix(100) : assignments.dropFirst(100)
                let rows = numbers.map { ["number": $0, "title": "PR \($0)"] as [String: Any] }
                let reviews: [[String: Any]] = review.map { [["number": 2, "title": "PR 2",
                                                             "viewerLatestReviewRequest": ["id": $0]]] } ?? []
                let data: [String: Any] = [
                    "repository": ["pullRequests": ["totalCount": count]],
                    "assignments": ["issueCount": assignments.count + (partial ? 1 : 0), "nodes": rows,
                                    "pageInfo": ["hasNextPage": cursor == "1" && assignments.count > 100, "endCursor": "more"]],
                    "reviews": ["issueCount": reviews.count, "nodes": reviews]
                ]
                pages["/graphql/monitor|example/review|\(cursor)"] = [
                    "body": ["data": data], "status": status, "headers": ["Retry-After": "20"]
                ]
            }
            let response: [String: Any] = ["pages": pages, "pull": [:], "files": []]
            try JSONSerialization.data(withJSONObject: response).write(to: fixture, options: .atomic)
        }

        precondition(monitor.showBadge && !monitor.notifyAssignments && !monitor.notifyReviews)
        monitor.notifyAssignments = true
        monitor.notifyReviews = true
        try write(302, assignments: [1])
        var task = start()
        try await waitUntil { monitor.openCount(for: repo) == 302 }
        precondition(alerts() == 0 && tabs.allSatisfy { monitor.repositories(for: $0.root).count == 1 })
        precondition(monitor.notifications.map(\.number) == [1] && monitor.unreadCount == 1)
        try write(303, assignments: [1, 2], review: "request")
        monitor.refresh()
        try await waitUntil { monitor.pendingLink?.number == 2 }
        precondition(alerts() == 1)
        precondition(monitor.notifications.count == 2 && monitor.unreadCount == 1)
        let combined = monitor.notifications.first { $0.number == 2 }
        precondition(combined?.reason == "PR assigned and review requested" && combined?.isUnread == false)
        task.cancel()
        await task.value

        monitor = PullMonitor(defaults: defaults)
        task = start()
        try await waitUntil { monitor.openCount(for: repo) == 303 }
        precondition(alerts() == 1)
        precondition(monitor.notifications.filter(\.isUnread).map(\.number) == [1])
        try write(304, assignments: [1], review: "request", partial: true)
        monitor.refresh()
        try await waitUntil { monitor.error != nil }
        precondition(monitor.openCount(for: repo) == 304)
        precondition(monitor.notifications.first { $0.number == 2 } == combined)
        try write(305, assignments: [1, 2], review: "request")
        monitor.refresh()
        try await waitUntil { monitor.openCount(for: repo) == 305 }
        precondition(monitor.error == nil && alerts() == 1)
        try write(306, assignments: [1], review: "re-request")
        monitor.refresh()
        try await waitUntil { alerts() == 2 }
        try write(307, assignments: [1, 2], review: "re-request")
        monitor.refresh()
        try await waitUntil { alerts() == 3 }

        try write(308, status: 429)
        monitor.refresh()
        try await waitUntil { monitor.error != nil }
        try write(309)
        monitor.refresh()
        try await Task.sleep(for: .milliseconds(150))
        precondition(monitor.openCount(for: repo) == 307)
        task.cancel()
        await task.value

        account.generation = UUID()
        account.login = "second"
        try write(310, assignments: [3, 4])
        task = start()
        try await waitUntil { monitor.openCount(for: repo) == 310 }
        precondition(alerts() == 3 && monitor.pendingLink == nil)
        precondition(Set(monitor.notifications.map(\.number)) == [3, 4] && monitor.unreadCount == 2)
        task.cancel()
        await task.value

        try write(2030, assignments: Array(1...134), review: "request")
        let destination = monitor.repositories(for: tabs[0].root)[0]
        let snapshot = try await account.client!.pullSnapshot(destination, interests: [.assignments, .reviews])
        precondition(snapshot.matches[.assignments]?.count == 134 && snapshot.matches[.reviews]?.count == 1)
        setenv("TRUGIT_PULL_PERMISSION", "denied", 1)
        task = start()
        try await waitUntil { monitor.openCount(for: repo) == 2030 }
        precondition(monitor.permissionDenied && alerts() == 3)
        // Account one already read #2. This account has its own read state.
        precondition(monitor.notifications.count == 134 && monitor.unreadCount == 134)
        monitor.markAllRead()
        precondition(monitor.unreadCount == 0 && monitor.notifications.count == 134)

        try write(2031, assignments: [1, 2], review: "request")
        monitor.refresh()
        try await waitUntil { monitor.openCount(for: repo) == 2031 }
        precondition(monitor.notifications.count == 2 && monitor.unreadCount == 0)
        try write(2032, assignments: [1, 2], review: "new-request")
        monitor.refresh()
        try await waitUntil { monitor.openCount(for: repo) == 2032 }
        precondition(monitor.notifications.filter(\.isUnread).map(\.number) == [2] && alerts() == 3)
        monitor.open(monitor.notifications.first { $0.number == 2 }!)
        precondition(monitor.pendingLink?.number == 2 && monitor.unreadCount == 0)
        task.cancel()
        await task.value

        account.client = nil
        account.login = ""
        account.generation = UUID()
        await start().value
        precondition(monitor.openCount(for: repo) == nil)
        precondition(monitor.notifications.isEmpty && monitor.pendingLink == nil)
        print("Pull monitor checks passed")
    }
}
