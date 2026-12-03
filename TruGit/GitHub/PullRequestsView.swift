import SwiftUI

struct PullRequestsView: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(AvatarPreferences.self) private var avatars
    let root: URL
    let remotes: [String]
    let branch: String
    let back: () -> Void
    @AppStorage("pullRequestSidebarExpanded") private var showsInbox = true
    @Environment(\.openSettings) private var openSettings
    @AppStorage(PreferenceKey.settingsSection) private var settingsSection = SettingsSection.workspace
    @Environment(GitHubAccount.self) private var account
    @State private var repos: [GitHubRepository] = []
    @State private var selectedRepo: GitHubRepository?
    @State private var discovering = true
    @State private var discoveryError: String?
    @State private var discoveryAttempt = 0
    @State private var linkedPull: PullRequestLink?
    @State private var enteringLink = false

    private var activeRepo: GitHubRepository? { linkedPull?.repository ?? selectedRepo }
    private var availableRepos: [GitHubRepository] {
        guard let activeRepo, !repos.contains(activeRepo) else { return repos }
        return repos + [activeRepo]
    }

    private var repositorySelection: Binding<GitHubRepository?> {
        Binding(get: { activeRepo }, set: { repo in
            selectedRepo = repo
            linkedPull = nil
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: zoom(12)) {
                inboxVisibilityButton
                Divider().frame(height: zoom(20))
                Button(action: back) { Label("Back to graph", systemImage: "chevron.left") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                Divider().frame(height: zoom(20))
                Label("Pull requests", systemImage: "arrow.triangle.pull")
                    .font(.system(size: zoom(16), weight: .semibold))
                if availableRepos.count > 1 {
                    Picker("GitHub repository", selection: repositorySelection) {
                        ForEach(availableRepos) { Text($0.id).tag(Optional($0)) }
                    }.labelsHidden().fixedSize()
                } else if let activeRepo {
                    Text(activeRepo.id).font(zoom.font(.callout).monospaced()).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: zoom(8))
                Button("Open PR Link…", systemImage: "link") { enteringLink = true }
                    .buttonStyle(.borderless)
                    .help("Open a GitHub pull request from its URL")
                    .disabled(account.client == nil)
                Button {
                    settingsSection = .github
                    openSettings()
                } label: {
                    if !account.login.isEmpty, let preset = avatars.appearance.preset(for: .github(account.login)) {
                        HStack(spacing: zoom(6)) {
                            AvatarArtwork(preset: preset, size: 20)
                            Text(account.login)
                        }
                    } else {
                        Label(account.login.isEmpty ? "Account" : account.login, systemImage: "person.crop.circle")
                    }
                }.buttonStyle(.plain).help("GitHub account settings")
            }.padding(.horizontal, zoom(16)).frame(height: zoom(48)).background(theme.pull.rail)
            Divider()
            Group {
                if let api = account.client {
                    if let discoveryError, linkedPull == nil {
                        VStack { Text(discoveryError); Button("Retry") { discoveryAttempt += 1 } }
                    } else if let activeRepo {
                        PullBrowser(api: api, login: account.login, repo: activeRepo, remotes: repos, branch: branch,
                                    showsInbox: $showsInbox, linkedNumber: linkedPull?.number)
                            .id(BrowserSession(repo: activeRepo, account: account.generation, link: linkedPull?.id))
                    } else if discovering { ProgressView() }
                    else {
                        ContentUnavailableView("No GitHub Remote", systemImage: "network",
                                               description: Text("Add a github.com remote to this local repository to view its pull requests."))
                    }
                } else if account.restoration == .resolved && !account.hasStoredToken {
                    ScrollView {
                        GitHubAccountView().frame(maxWidth: .infinity).padding(.vertical, zoom(32))
                    }
                } else {
                    GitHubConnectionStatus()
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(theme.pull.canvas)
        .sheet(isPresented: $enteringLink) {
            OpenPullRequestLinkSheet { link in
                linkedPull = PullRequestLink(repository: repos.first {
                    $0.id.caseInsensitiveCompare(link.repository.id) == .orderedSame
                } ?? link.repository, number: link.number)
            }
            .appZoomTypography()
        }
        .task { account.restore() }
        .task(id: Discovery(remotes: remotes, attempt: discoveryAttempt)) {
            discovering = true
            discoveryError = nil
            do {
                let list = try await GitHubRepository.destinations(in: root, remotes: remotes)
                try Task.checkCancellation()
                repos = list
                if !list.contains(where: { $0 == selectedRepo }) { selectedRepo = list.first }
            } catch { if !Task.isCancelled { discoveryError = error.localizedDescription } }
            if !Task.isCancelled { discovering = false }
        }
    }
    private var inboxVisibilityButton: some View {
        let title = showsInbox ? "Hide PR List" : "Show PR List"
        return Button(title, systemImage: "sidebar.leading") { showsInbox.toggle() }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .fixedSize()
            .help(title)
    }

    private struct Discovery: Equatable { let remotes: [String]; let attempt: Int }
    private struct BrowserSession: Hashable { let repo: GitHubRepository; let account: UUID; let link: UUID? }
}

private struct PullRequestLink {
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

private struct OpenPullRequestLinkSheet: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    let open: (PullRequestLink) -> Void

    var body: some View {
        let link = PullRequestLink(url)
        VStack(alignment: .leading, spacing: zoom(14)) {
            Text("Open Pull Request Link").font(zoom.font(.headline))
            VStack(alignment: .leading, spacing: zoom(5)) {
                Text("GitHub pull request URL").font(zoom.font(.callout))
                TextField("GitHub pull request URL", text: $url, prompt: Text("https://github.com/owner/repo/pull/123"))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("pull-request-url")
                if !url.isEmpty && link == nil {
                    Text("Enter a link to a pull request on github.com.")
                        .font(zoom.font(.caption)).foregroundStyle(.secondary)
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Open Pull Request") {
                    guard let link else { return }
                    open(link)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(link == nil)
            }
        }
        .padding(zoom(20))
        .frame(width: zoom(440))
    }
}

struct PullBrowser: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(AvatarPreferences.self) private var avatars
    let api: GitHubAPI
    let login: String
    let repo: GitHubRepository
    let remotes: [GitHubRepository]
    let branch: String
    @Binding var showsInbox: Bool
    @State private var filter = "open"
    @State private var order = PullRequestOrder.updated
    @State private var reviewFilter = PullReviewFilter.any
    @State private var reviews: [Int: PersonalPullReview] = [:]
    @State private var reviewStatusUnavailable = false
    @State private var search = ""
    @State private var expanded = false
    @State private var rows: [PullRequestSummary] = []
    @State private var selected: Int?
    @State private var loading = true
    @State private var error: String?
    @State private var revision = 0
    @State private var detailRevision = 0
    @State private var creating = false
    @State private var preferred: Int?
    @State private var inboxWidth: CGFloat = 328
    @State private var draggingInboxWidth: CGFloat?
    @State private var nextPage: Request?
    @State private var requestedPage: Request?
    @State private var loadedScope: Scope?
    @State private var closeTarget: Int?
    @State private var closingNumber: Int?
    @State private var closeError: String?

    init(api: GitHubAPI, login: String, repo: GitHubRepository, remotes: [GitHubRepository], branch: String,
         showsInbox: Binding<Bool>, linkedNumber: Int?) {
        self.api = api
        self.login = login
        self.repo = repo
        self.remotes = remotes
        self.branch = branch
        _showsInbox = showsInbox
        _selected = State(initialValue: linkedNumber)
    }

    private struct Scope: Equatable {
        let state: String
        let order: PullRequestOrder
        let search: String
        let review: PullReviewFilter
    }

    private struct Request: Equatable {
        let scope: Scope
        let revision: Int
        let page: Int

        func next() -> Self { Self(scope: scope, revision: revision, page: page + 1) }
    }

    private var scope: Scope {
        Scope(state: filter, order: order,
              search: String(search.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160)), review: reviewFilter)
    }

    private var request: Request {
        if let requestedPage, requestedPage.scope == scope, requestedPage.revision == revision { return requestedPage }
        return Request(scope: scope, revision: revision, page: 1)
    }

    private var visibleRows: [PullRequestSummary] { loadedScope == scope ? rows : [] }

    var body: some View {
        let current = request
        GeometryReader { geometry in
            let minimum: CGFloat = 274
            let maximum = max(minimum, min(500, geometry.size.width / zoom.scale - 460))
            let width = min(draggingInboxWidth ?? inboxWidth, maximum)
            let fullList = showsInbox && expanded
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    if showsInbox && !fullList {
                        Spacer().frame(width: zoom(width + 8))
                    }
                    detail
                }
                .opacity(fullList ? 0 : 1)
                .accessibilityHidden(fullList)
                .allowsHitTesting(!fullList)

                if showsInbox {
                    HStack(spacing: 0) {
                        inbox(columns: fullList)
                            .frame(width: fullList ? geometry.size.width : zoom(width))
                        if !fullList {
                            inboxDivider(width: width, limits: minimum...maximum)
                                .frame(width: zoom(8))
                        }
                    }
                }
            }
        }
        .onChange(of: showsInbox) {
            if !showsInbox {
                expanded = false
                draggingInboxWidth = nil
            }
        }
        .onChange(of: scope) { requestedPage = nil }
        .task(id: current) { await load(current) }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let closeError {
                HStack(spacing: zoom(8)) {
                    Text(closeError).font(zoom.font(.callout)).foregroundStyle(theme.pull.amber).textSelection(.enabled)
                    Spacer(minLength: zoom(8))
                    Button("Dismiss") { self.closeError = nil }
                }
                .padding(zoom(10))
                .background(theme.pull.inset)
            }
        }
        .alert("Close pull request #\(closeTarget ?? 0)?", isPresented: confirmingClose, presenting: closeTarget) { number in
            Button("Cancel", role: .cancel) {}
            Button("Close Pull Request", role: .destructive) { Task { await closePull(number) } }
        } message: { _ in
            Text("GitHub will close this pull request without merging it.")
        }
        .sheet(isPresented: $creating) {
            NewPullRequestView(api: api, repo: repo, repos: remotes, localBranch: branch) { created in
                preferred = created.number
                filter = "open"
                reviewFilter = .any
                search = ""
                expanded = false
                revision += 1
            }
            .appZoomTypography()
        }
    }

    private func inboxDivider(width: CGFloat, limits: ClosedRange<CGFloat>) -> some View {
        WidthDivider(label: "Pull request inbox width", width: width, limits: limits, collapse: { showsInbox = false }) { proposed, finished in
            if finished {
                inboxWidth = proposed
                draggingInboxWidth = nil
            } else {
                draggingInboxWidth = proposed
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let selected {
            PullDetailView(api: api, repo: repo, number: selected, login: login, refresh: detailRevision,
                           closing: closingNumber == selected, didSubmitReview: { revision += 1 },
                           requestClose: { requestClosing(selected) })
                .id(selected)
        } else {
            ContentUnavailableView("Select a pull request", systemImage: "arrow.triangle.pull",
                                   description: Text("Open a pull request to review its code and conversation."))
                .frame(maxWidth: .infinity)
        }
    }

    private func inbox(columns: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            inboxControls
            Divider()
            if columns { columnHeadings }
            ScrollView {
                LazyVStack(spacing: columns ? 0 : 4) {
                    ForEach(visibleRows) { pull in
                        PullInboxRow(pull: pull, review: reviews[pull.number], order: order, columns: columns,
                                     selected: selected == pull.number, closing: closingNumber == pull.number) {
                            selected = pull.number
                            expanded = false
                        }
                        .contextMenu {
                            if let login = pull.user?.login {
                                Button("Assign avatar…", systemImage: "person.crop.circle") {
                                    avatars.editing = avatars.target(for: .github(login))
                                }
                            }
                            if pull.state == "open" {
                                Button(role: .destructive) { requestClosing(pull.number) } label: {
                                    Label("Close pull request…", systemImage: "xmark.circle")
                                }
                                .disabled(closingNumber != nil)
                            }
                        }
                    }
                    listMessage
                }
                .padding(.horizontal, zoom(columns ? 18 : 8))
                .padding(.vertical, zoom(5))
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(theme.pull.rail)
    }

    private var inboxControls: some View {
        VStack(spacing: zoom(9)) {
            HStack(spacing: zoom(8)) {
                statePicker
                Spacer(minLength: 0)
                if expanded { listCount }
                listActions
            }
            HStack(spacing: zoom(10)) {
                searchField
                if expanded { inboxFilters }
            }
            if !expanded { inboxFilters }
        }
        .padding(.horizontal, zoom(12)).padding(.vertical, zoom(11))
    }

    private var inboxFilters: some View {
        HStack(spacing: zoom(9)) {
            reviewMenu
            Spacer(minLength: 0)
            sortMenu
            listModeButton
        }
        .fixedSize(horizontal: expanded, vertical: false)
    }

    private var reviewMenu: some View {
        Menu {
            ForEach(PullReviewFilter.allCases, id: \.self) { filter in
                Button {
                    reviewFilter = filter
                } label: {
                    if filter == reviewFilter { Label(filter.title, systemImage: "checkmark") }
                    else { Text(filter.title) }
                }
            }
        } label: {
            Label(reviewFilter == .any ? "My review" : reviewFilter.title, systemImage: "line.3.horizontal.decrease")
                .lineLimit(1).font(zoom.font(.caption).weight(.medium))
                .foregroundStyle(reviewFilter == .any ? Color.primary : theme.pull.blue)
        }
        .menuStyle(.borderlessButton)
        .accessibilityLabel("My review")
        .accessibilityValue(reviewFilter.title)
        .help("Filter by your GitHub reviews")
    }

    private var statePicker: some View {
        Picker("Status", selection: $filter) {
            Text("Open").tag("open")
            Text("Closed").tag("closed")
        }
        .pickerStyle(.segmented).labelsHidden().frame(width: zoom(132))
    }

    private var searchField: some View {
        HStack(spacing: zoom(8)) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search pull requests", text: $search)
                .textFieldStyle(.plain)
                .accessibilityLabel("Search pull requests")
                .help("Search titles, @author, or #number")
            if !search.isEmpty {
                inboxButton("Clear search", icon: "xmark.circle.fill") { search = "" }
            }
        }
        .padding(.horizontal, zoom(9)).padding(.vertical, zoom(8))
        .background(theme.pull.inset, in: RoundedRectangle(cornerRadius: zoom(6)))
        .overlay { RoundedRectangle(cornerRadius: zoom(6)).strokeBorder(theme.pull.stroke).allowsHitTesting(false) }
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort pull requests", selection: $order) {
                ForEach(PullRequestOrder.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: zoom(11), weight: .semibold))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("Sort pull requests")
        .help("Sort · \(order.title)")
    }

    private var listActions: some View {
        HStack(spacing: zoom(8)) {
            inboxButton("Refresh pull requests", icon: "arrow.clockwise") {
                revision += 1
                detailRevision += 1
            }
            if remotes.contains(repo) {
                Button { creating = true } label: { Label("New PR", systemImage: "plus") }
                    .buttonStyle(PullPrimaryButton())
            }
        }
        .fixedSize()
    }

    private var listModeButton: some View {
        Button { expanded.toggle() } label: {
            if expanded {
                Label("Split view", systemImage: "rectangle.split.2x1").font(zoom.font(.caption).weight(.medium))
            } else {
                Image(systemName: "arrow.up.left.and.arrow.down.right").font(zoom.font(.caption).weight(.medium))
            }
        }
        .buttonStyle(.borderless).fixedSize()
        .accessibilityLabel(expanded ? "Return to split view" : "Expand pull request list")
        .help(expanded ? "Return to split view" : "Expand pull request list")
    }

    @ViewBuilder
    private var listCount: some View {
        if !visibleRows.isEmpty {
            let count = visibleRows.count
            Text(nextPage == nil ? (count == 1 ? "1 pull request" : "\(count) pull requests") : "\(count) loaded")
                .font(zoom.font(.caption).monospacedDigit()).foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func inboxButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: icon, action: action)
            .labelStyle(.iconOnly).buttonStyle(.plain)
            .foregroundStyle(.secondary).padding(zoom(2))
            .help(title).accessibilityLabel(title)
    }

    private var columnHeadings: some View {
        HStack(spacing: zoom(16)) {
            Text("Pull request").frame(maxWidth: .infinity, alignment: .leading)
            Text("Author").frame(width: zoom(PullInboxRow.authorWidth), alignment: .leading)
            Text(order.dateHeading).frame(width: zoom(PullInboxRow.dateWidth), alignment: .leading)
            Text("Status").frame(width: zoom(PullInboxRow.statusWidth), alignment: .leading)
        }
        .font(zoom.font(.caption).weight(.semibold)).foregroundStyle(.secondary)
        .padding(.horizontal, zoom(30)).padding(.vertical, zoom(9))
        .background(theme.pull.inset)
    }

    @ViewBuilder
    private var listMessage: some View {
        if let error {
            Text(error).font(zoom.font(.caption)).foregroundStyle(theme.pull.amber)
                .textSelection(.enabled).padding(zoom(12))
        } else if loading {
            ProgressView().controlSize(.small).padding(zoom(12))
                .accessibilityLabel("Loading pull requests")
        } else {
            if reviewStatusUnavailable {
                VStack(spacing: zoom(6)) {
                    Text("Some review statuses are unavailable.")
                        .font(zoom.font(.caption)).foregroundStyle(theme.pull.amber)
                    Button("Retry review status") { revision += 1 }
                        .buttonStyle(.link)
                }
                .padding(zoom(12))
            }
            if let nextPage, nextPage.scope == scope, nextPage.revision == revision {
                Button(visibleRows.isEmpty && reviewFilter != .any ? "Search more pull requests" : "Load more") {
                    requestedPage = nextPage
                }
                .padding(zoom(12))
            } else if visibleRows.isEmpty && !reviewStatusUnavailable {
                Label(emptyListTitle, systemImage: scope.search.isEmpty && reviewFilter == .any ? "tray" : "magnifyingglass")
                    .font(zoom.font(.callout)).foregroundStyle(.secondary).padding(.vertical, zoom(18))
            }
        }
    }

    private var emptyListTitle: String {
        if reviewFilter != .any { return "No pull requests match your review filter" }
        return scope.search.isEmpty ? "No \(filter) pull requests" : "No matching \(filter) pull requests"
    }

    private struct InboxPage {
        let items: [PullRequestSummary]
        let reviews: [Int: PersonalPullReview]
        let reviewStatusUnavailable: Bool
        let next: Request?
    }

    private func fetchInboxPage(_ first: Request) async throws -> InboxPage {
        // A filter can exclude an entire page. Check the next few pages before asking to continue.
        var page = try await fetchPage(first)
        for _ in 0..<2 {
            guard page.items.isEmpty, !page.reviewStatusUnavailable, let next = page.next else { break }
            page = try await fetchPage(next)
        }
        return page
    }

    private func fetchPage(_ request: Request) async throws -> InboxPage {
        let incoming = request.scope
        let result = try await api.pulls(repo, state: incoming.state, order: incoming.order,
                                         search: incoming.search, page: request.page)
        let numbers = Set(result.items.map(\.number)).sorted()
        let reviewStatus = (try? await api.personalReviews(repo, numbers: numbers, login: login)) ?? [:]
        try Task.checkCancellation()
        let matches = result.items.filter { incoming.review.includes(reviewStatus[$0.number]) }
        return InboxPage(items: matches, reviews: reviewStatus, reviewStatusUnavailable: reviewStatus.count != numbers.count,
                         next: result.more ? request.next() : nil)
    }

    private func load(_ request: Request) async {
        let incoming = request.scope
        let previousScope = loadedScope
        let replaced = previousScope != incoming
        loading = true
        error = nil
        defer { if !Task.isCancelled { loading = false } }
        if replaced {
            if let previousScope, previousScope.state != incoming.state { selected = nil }
            rows = []
            nextPage = nil
            reviews = [:]
            reviewStatusUnavailable = false
        }
        do {
            if previousScope?.search != incoming.search && !incoming.search.isEmpty {
                try await Task.sleep(for: .milliseconds(350))
            }
            let result = try await fetchInboxPage(request)
            try Task.checkCancellation()
            let replacingRows = request.page == 1
            var existing = replacingRows ? [] : Set(rows.map(\.number))
            let newRows = result.items.filter { existing.insert($0.number).inserted }
            rows = replacingRows ? newRows : rows + newRows
            reviews = replacingRows ? result.reviews : reviews.merging(result.reviews) { _, latest in latest }
            reviewStatusUnavailable = result.reviewStatusUnavailable || (!replacingRows && reviewStatusUnavailable)
            loadedScope = incoming
            nextPage = result.next
            updateSelection(previousScope: previousScope, incoming: incoming)
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    private func updateSelection(previousScope: Scope?, incoming: Scope) {
        if let preferred {
            selected = preferred
            self.preferred = nil
        } else if selected == nil {
            selected = rows.first?.number
        } else if let previousScope, previousScope.search != incoming.search,
                  !rows.contains(where: { $0.number == selected }) {
            selected = rows.first?.number
        }
    }

    private var confirmingClose: Binding<Bool> {
        Binding(get: { closeTarget != nil }, set: { if !$0 { closeTarget = nil } })
    }

    private func requestClosing(_ number: Int) {
        guard closingNumber == nil else { return }
        closeTarget = number
    }

    private func closePull(_ number: Int) async {
        guard closingNumber == nil else { return }
        closingNumber = number
        closeError = nil
        defer { closingNumber = nil }
        do {
            _ = try await api.closePull(repo, number)
            if filter == "open" { rows.removeAll { $0.number == number } }
            if selected == number { detailRevision += 1 }
            revision += 1
        } catch {
            closeError = error.localizedDescription
        }
    }

}

private struct PullInboxRow: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    static let authorWidth: CGFloat = 180
    static let dateWidth: CGFloat = 118
    static let statusWidth: CGFloat = 74

    let pull: PullRequestSummary
    let review: PersonalPullReview?
    let order: PullRequestOrder
    let columns: Bool
    let selected: Bool
    let closing: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            if columns { tableRow } else { compactRow }
        }
        .buttonStyle(.plain)
        .background {
            let shape = RoundedRectangle(cornerRadius: zoom(7))
            shape.fill(selected ? theme.pull.blue.opacity(0.14) : hovering ? theme.pull.surface : .clear)
            if selected {
                shape.strokeBorder(theme.pull.blue.opacity(0.42))
                    .shadow(color: theme.pull.blue.opacity(theme.neonGlowOpacity * 0.55), radius: 4)
            }
        }
        .overlay(alignment: .bottom) {
            if columns && !selected { Divider().padding(.horizontal, zoom(11)) }
        }
        .onHover { hovering = $0 }
        .accessibilityLabel("\(pull.title), #\(pull.number), \(pull.author), \(order.dateHeading) \(dateText), \(pull.status.rawValue)")
        .accessibilityIdentifier("pull-request-\(pull.number)")
        .accessibilityValue(reviewAccessibilityValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(pull.title)
    }

    private var tableRow: some View {
        HStack(spacing: zoom(16)) {
            VStack(alignment: .leading, spacing: zoom(5)) {
                title
                HStack(spacing: zoom(8)) {
                    number
                    reviewLabels
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            author.frame(width: zoom(Self.authorWidth), alignment: .leading)
            date.frame(width: zoom(Self.dateWidth), alignment: .leading)
            PullStatus(status: pull.status).frame(width: zoom(Self.statusWidth), alignment: .leading)
        }
        .padding(.horizontal, zoom(12)).padding(.vertical, zoom(9))
        .contentShape(Rectangle())
    }

    private var compactRow: some View {
        VStack(alignment: .leading, spacing: zoom(7)) {
            HStack(spacing: zoom(7)) {
                number
                if pull.status != .open { PullStatus(status: pull.status) }
                Spacer(minLength: 0)
                if closing { ProgressView().controlSize(.small).accessibilityHidden(true) }
                date.fixedSize()
            }
            title
            author
            if review?.outcome != nil || review?.requested == true {
                reviewLabels
            }
        }
        .padding(.horizontal, zoom(11)).padding(.vertical, zoom(10))
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var reviewLabels: some View {
        if let review {
            HStack(spacing: zoom(5)) {
                if let outcome = review.outcome {
                    let (icon, color): (String, Color) = switch outcome {
                    case .approved: ("checkmark.circle.fill", theme.pull.mint)
                    case .changesRequested: ("exclamationmark.bubble.fill", theme.pull.amber)
                    case .commented: ("text.bubble.fill", theme.pull.blue)
                    case .dismissed: ("arrow.uturn.backward.circle", Color.secondary)
                    }
                    reviewLabel(outcome.title, icon: icon, tint: color)
                }
                if review.requested {
                    reviewLabel("Requested", icon: "bell", tint: theme.pull.violet)
                        .help("GitHub has requested your review")
                }
            }
        }
    }

    private func reviewLabel(_ title: String, icon: String, tint: Color) -> some View {
        Label(title, systemImage: icon)
            .font(zoom.font(.caption2).weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(tint)
            .padding(.horizontal, zoom(6)).padding(.vertical, zoom(3))
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: zoom(4)))
    }

    private var reviewAccessibilityValue: String {
        if closing { return "Closing pull request" }
        guard let review else { return "My review status unavailable" }
        let outcome = review.outcome.map { "My review: \($0.title)" }
        let requested = review.requested ? "Review requested from me" : nil
        let labels = [outcome, requested].compactMap { $0 }
        return labels.isEmpty ? "No review from me" : labels.joined(separator: ", ")
    }

    private var title: some View {
        Text(pull.title)
            .font(.system(size: zoom(columns ? 15 : 14), weight: .semibold))
            .foregroundStyle(.primary).lineLimit(columns ? 2 : 3)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var number: some View {
        Text("#\(pull.number)").font(zoom.font(.caption).monospacedDigit()).foregroundStyle(.secondary)
    }

    private var author: some View {
        HStack(spacing: zoom(6)) {
            AuthorAvatar(name: pull.author, size: 22)
            Text(AuthorAvatar.displayName(for: pull.author)).lineLimit(1).truncationMode(.tail)
        }
        .font(.system(size: zoom(12), weight: .medium))
        .help(pull.author)
    }

    private var dateText: String {
        pull.date(for: order)?.formatted(date: .abbreviated, time: .omitted) ?? "—"
    }

    private var date: some View {
        Text(dateText)
            .font(.system(size: zoom(11), weight: .medium).monospacedDigit())
            .foregroundStyle(.secondary)
            .help(pull.date(for: order).map { order.dateHeading + " " + $0.formatted(date: .complete, time: .shortened) }
                  ?? order.dateHeading + " date unavailable")
    }
}
