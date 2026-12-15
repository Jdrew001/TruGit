import Foundation
import Observation
import UserNotifications

/// One subscription per GitHub repository, even when several tabs or worktrees share it.
@MainActor @Observable
final class PullMonitor: NSObject, UNUserNotificationCenterDelegate {
    typealias Interest = GitHubAPI.PullInterest

    struct Input: Equatable {
        struct Checkout: Equatable {
            let root: URL
            let remotes: [String]
        }
        let checkouts: [Checkout]
        let generation: UUID
        let showBadge: Bool
        let interests: Set<Interest>
    }

    private enum Key {
        static let badge = "showPullRequestBadge"
        static let assignments = "notifyPullAssignments"
        static let reviews = "notifyPullReviews"
        static func baseline(_ interest: Interest) -> String { "pullMonitor.v1." + interest.rawValue }
    }

    var showBadge: Bool {
        didSet { defaults.set(showBadge, forKey: Key.badge) }
    }
    var notifyAssignments: Bool {
        didSet { setPreference(notifyAssignments, key: Key.assignments, interest: .assignments) }
    }
    var notifyReviews: Bool {
        didSet { setPreference(notifyReviews, key: Key.reviews, interest: .reviews) }
    }
    private(set) var permissionDenied = false
    private(set) var error: String?
    var pendingLink: PullRequestLink?

    private let defaults: UserDefaults
    private var destinations: [URL: [GitHubRepository]] = [:]
    private var counts: [String: Int] = [:]
    private var login = ""
    private var queuedClick: (login: String, repository: String, number: Int)?
    private var retryAt: Date?
    private var updates: AsyncStream<Void>.Continuation?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        showBadge = defaults.object(forKey: Key.badge) == nil || defaults.bool(forKey: Key.badge)
        notifyAssignments = defaults.bool(forKey: Key.assignments)
        notifyReviews = defaults.bool(forKey: Key.reviews)
        super.init()
        #if !TRUGIT_E2E
        UNUserNotificationCenter.current().delegate = self
        #endif
    }

    private func setPreference(_ enabled: Bool, key: String, interest: Interest) {
        defaults.set(enabled, forKey: key)
        if !enabled { defaults.removeObject(forKey: Key.baseline(interest)) }
    }

    func input(tabs: [RepositoryTab], account: GitHubAccount) -> Input {
        var interests = Set<Interest>()
        if notifyAssignments { interests.insert(.assignments) }
        if notifyReviews { interests.insert(.reviews) }
        let checkouts = tabs.filter { !$0.snapshot.remotes.isEmpty }.map {
            Input.Checkout(root: $0.root, remotes: $0.snapshot.remotes)
        }
        return Input(checkouts: checkouts, generation: account.generation, showBadge: showBadge, interests: interests)
    }

    func openCount(for repo: GitHubRepository) -> Int? { showBadge ? counts[repo.id.lowercased()] : nil }
    func repositories(for root: URL) -> [GitHubRepository] { destinations[root] ?? [] }
    func refresh() { updates?.yield() }

    /// Called from the window's structured task. A refresh during a poll queues just one follow-up.
    func run(_ input: Input, account: GitHubAccount) async {
        guard !Task.isCancelled, input.generation == account.generation else { return }
        updates?.finish()
        error = nil
        if login != account.login.lowercased() {
            if !login.isEmpty {
                queuedClick = nil
                pendingLink = nil
                #if !TRUGIT_E2E
                UNUserNotificationCenter.current().removeAllDeliveredNotifications()
                #endif
            }
            login = account.login.lowercased()
            counts = [:]
            destinations = [:]
            retryAt = nil
        }
        if input.interests.isEmpty { permissionDenied = false }
        guard let api = account.client, !input.checkouts.isEmpty, input.showBadge || !input.interests.isEmpty else {
            destinations = [:]
            counts = [:]
            if !input.interests.isEmpty {
                let granted = await authorized()
                if !Task.isCancelled { permissionDenied = !granted }
            }
            return
        }

        let (events, trigger) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        updates = trigger
        let timer = Task {
            while !Task.isCancelled {
                try await Task.sleep(for: .seconds(Self.interval))
                trigger.yield()
            }
        }
        defer { timer.cancel(); trigger.finish() }
        trigger.yield()
        for await _ in events {
            guard !Task.isCancelled, account.generation == input.generation else { return }
            let denied = input.interests.isEmpty ? false : !(await authorized())
            guard !Task.isCancelled, account.generation == input.generation else { return }
            permissionDenied = denied
            await poll(input, api: api, account: account)
        }
    }

    private static var interval: Int {
        #if TRUGIT_E2E
        if let raw = ProcessInfo.processInfo.environment["TRUGIT_PULL_POLL_SECONDS"], let seconds = Int(raw) {
            return max(1, seconds)
        }
        #endif
        return 120
    }

    private func poll(_ input: Input, api: GitHubAPI, account: GitHubAccount) async {
        var current = [URL: [GitHubRepository]]()
        var repositories = [String: GitHubRepository]()
        var failure: String?
        for checkout in input.checkouts {
            do {
                let repos = try await GitHubRepository.destinations(in: checkout.root, remotes: checkout.remotes)
                current[checkout.root] = repos
                for repo in repos { repositories[repo.id.lowercased()] = repo }
            } catch { failure = "Couldn’t read GitHub remotes for an open repository." }
            guard !Task.isCancelled, input.generation == account.generation else { return }
        }
        destinations = current
        counts = counts.filter { repositories[$0.key] != nil }
        resolveClick()
        let interests = permissionDenied ? [] : input.interests
        guard input.showBadge || !interests.isEmpty else { return }
        if let retryAt, retryAt > .now { return }
        for (key, repo) in repositories {
            guard !Task.isCancelled, input.generation == account.generation else { return }
            do {
                let snapshot = try await api.pullSnapshot(repo, interests: interests)
                guard !Task.isCancelled, input.generation == account.generation else { return }
                counts[key] = snapshot.openCount
                if snapshot.matches.count < interests.count {
                    failure = "GitHub returned incomplete pull request alerts for \(repo.id)."
                }
                if !(await notifyChanges(snapshot, repo: repo)) {
                    failure = "Couldn’t send a notification for \(repo.id). TruGit will retry."
                }
            } catch {
                guard !Task.isCancelled, input.generation == account.generation else { return }
                if let retry = (error as? GitHubFailure)?.retryAt {
                    retryAt = retry
                    failure = "GitHub limited requests. TruGit will retry automatically."
                    break
                }
                counts[key] = nil
                failure = "Couldn’t update pull requests for \(repo.id)."
            }
        }
        guard !Task.isCancelled, input.generation == account.generation else { return }
        error = failure
    }

    /// Persist only IDs. The absence of a baseline means the first successful poll is silent.
    private func notifyChanges(_ snapshot: GitHubAPI.PullSnapshot, repo: GitHubRepository) async -> Bool {
        let key = login + "/" + repo.id.lowercased()
        var changes: [Int: Alert] = [:]
        for (interest, matches) in snapshot.matches {
            let storage = Key.baseline(interest)
            var baselines = defaults.dictionary(forKey: storage) as? [String: [String: String]] ?? [:]
            let previous = baselines[key]
            var active = [String: String]()
            for pull in matches {
                let number = String(pull.number)
                let id = interest == .reviews ? pull.viewerLatestReviewRequest?.id ?? number : number
                if let previous, previous[number] != id {
                    // Only advance the baseline after macOS accepts the notification.
                    active[number] = previous[number]
                    changes[pull.number, default: Alert(pull: pull)].reasons[interest] = id
                } else {
                    active[number] = id
                }
            }
            if previous != active {
                baselines[key] = active
                defaults.set(baselines, forKey: storage)
            }
        }
        var succeeded = true
        for alert in changes.values {
            guard !Task.isCancelled else { return false }
            do {
                try await deliver(alert, repo: repo)
                for (interest, id) in alert.reasons {
                    let storage = Key.baseline(interest)
                    guard var baselines = defaults.dictionary(forKey: storage) as? [String: [String: String]],
                          baselines[key] != nil else { continue }
                    baselines[key]?[String(alert.pull.number)] = id
                    defaults.set(baselines, forKey: storage)
                }
            } catch { succeeded = false }
        }
        return succeeded
    }

    private struct Alert {
        let pull: GitHubAPI.MonitoredPull
        var reasons: [Interest: String] = [:]

        var reason: String {
            if reasons.count == 2 { return "PR assigned and review requested" }
            return reasons[.reviews] != nil ? "Review requested" : "PR assigned"
        }
    }

    private func authorized() async -> Bool {
        #if TRUGIT_E2E
        return ProcessInfo.processInfo.environment["TRUGIT_PULL_PERMISSION"] != "denied"
        #else
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined: return (try? await center.requestAuthorization(options: [.alert])) == true
        case .authorized, .provisional: return true
        default: return false
        }
        #endif
    }

    private func deliver(_ alert: Alert, repo: GitHubRepository) async throws {
        let number = alert.pull.number
        let title = alert.pull.title
        #if TRUGIT_E2E
        let environment = ProcessInfo.processInfo.environment
        if let path = environment["TRUGIT_PULL_ALERT_LOG"] {
            let line: [String: Any] = ["repository": repo.id, "number": number, "title": title, "reason": alert.reason]
            let file = URL(fileURLWithPath: path)
            var data = (try? Data(contentsOf: file)) ?? Data()
            data.append(try JSONSerialization.data(withJSONObject: line))
            data.append(10)
            try data.write(to: file, options: .atomic)
        }
        if environment["TRUGIT_PULL_AUTO_OPEN"] == "1" {
            receivedClick(login: login, repository: repo.id, number: number)
        }
        #else
        let content = UNMutableNotificationContent()
        content.title = "\(alert.reason) · \(repo.id)"
        content.body = "#\(number) — \(title)"
        content.userInfo = ["login": login, "repository": repo.id, "number": number]
        let identifier = "pull.\(login).\(repo.id.lowercased()).\(number)"
        try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
        #endif
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping @Sendable () -> Void) {
        defer { completionHandler() }
        let info = response.notification.request.content.userInfo
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let login = info["login"] as? String, let repository = info["repository"] as? String,
              let number = info["number"] as? Int, number > 0 else { return }
        Task { @MainActor [weak self] in self?.receivedClick(login: login, repository: repository, number: number) }
    }

    private func receivedClick(login: String, repository: String, number: Int) {
        queuedClick = (login, repository, number)
        resolveClick()
    }

    private func resolveClick() {
        // A notification can launch the app before account and repository restoration finish.
        guard let click = queuedClick, !login.isEmpty else { return }
        guard click.login == login else { queuedClick = nil; return }
        for repos in destinations.values {
            if let repo = repos.first(where: { $0.id.caseInsensitiveCompare(click.repository) == .orderedSame }) {
                queuedClick = nil
                pendingLink = PullRequestLink(repository: repo, number: click.number)
                return
            }
        }
    }
}
