import SwiftUI

struct PullRequestsView: View {
    @Environment(SettingsPresentation.self) private var settings
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let root: URL
    let remotes: [String]
    let branch: String
    let didMerge: (String) -> Void
    @Binding var linkedPull: PullRequestLink?
    @Binding var selectedRepo: GitHubRepository?
    let back: () -> Void
    @AppStorage("pullRequestSidebarExpanded") private var showsInbox = true
    @Environment(GitHubAccount.self) private var account
    @State private var repos: [GitHubRepository] = []
    @State private var discovering = true
    @State private var discoveryError: String?
    @State private var discoveryAttempt = 0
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
            toolbar
            Divider()
            Group {
                if let api = account.client {
                    if let discoveryError, linkedPull == nil {
                        VStack {
                            Text(discoveryError)
                            Button("Retry") { discoveryAttempt += 1 }
                                .buttonStyle(PullActionStyle(.secondary))
                        }
                    } else if let activeRepo {
                        let session = BrowserSession(apiHost: GitHubAPI.baseURL, repo: activeRepo,
                                                     account: account.generation, link: linkedPull?.id)
                        PullBrowser(api: api, login: account.login, session: session, remotes: repos, branch: branch,
                                    root: root, showsInbox: $showsInbox, linkedNumber: linkedPull?.number, didMerge: didMerge)
                            .id(session)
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
        .workspaceSheet(isPresented: $enteringLink) {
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

    private var toolbar: some View {
        HStack(spacing: zoom(12)) {
            inboxVisibilityButton
            Button("Back to graph", systemImage: "chevron.left", action: back)
                .labelStyle(.iconOnly)
                .help("Back to graph")
            if availableRepos.count > 1 {
                Picker("GitHub repository", selection: repositorySelection) {
                    ForEach(availableRepos) { Text($0.id).tag(Optional($0)) }
                }
                .labelsHidden()
                .fixedSize()
            } else if let activeRepo {
                Label(activeRepo.id, systemImage: "arrow.triangle.pull")
                    .lineLimit(1).truncationMode(.middle)
                    .help(activeRepo.id)
            }
            Spacer(minLength: 0)
            Button("Open PR Link…", systemImage: "link") { enteringLink = true }
                .labelStyle(.iconOnly)
                .help("Open a GitHub pull request from its URL")
                .disabled(account.client == nil)
            accountButton
        }
        .font(.system(size: zoom(12), weight: .medium))
        .buttonStyle(PullControlStyle(.toolbar))
        .foregroundStyle(.secondary)
        .padding(.horizontal, zoom(12))
        .frame(height: zoom(32))
        .background(theme.pull.rail)
    }

    private var accountButton: some View {
        Button {
            settings.open(.accounts)
        } label: {
            if !account.login.isEmpty {
                HStack(spacing: zoom(5)) {
                    AuthorAvatar(name: account.login, size: 18)
                    Text(account.login).lineLimit(1)
                }
            } else {
                Label("Account", systemImage: "person.crop.circle")
                    .lineLimit(1)
            }
        }
        .help("GitHub account settings")
        .accessibilityIdentifier("pull-request-account")
    }

    private var inboxVisibilityButton: some View {
        let title = showsInbox ? "Hide PR List" : "Show PR List"
        return Button(title, systemImage: "sidebar.leading") { showsInbox.toggle() }
            .labelStyle(.iconOnly)
            .fixedSize()
            .help(title)
    }

    private struct Discovery: Equatable { let remotes: [String]; let attempt: Int }
}

private struct BrowserSession: Hashable {
    let apiHost: URL
    let repo: GitHubRepository
    let account: UUID
    let link: UUID?
}

private struct OpenPullRequestLinkSheet: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    let open: (PullRequestLink) -> Void

    var body: some View {
        let link = PullRequestLink(url)
        VStack(alignment: .leading, spacing: zoom(14)) {
            WorkspaceModalHeading(title: "Open Pull Request Link", icon: "link")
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
                Button("Cancel") { dismiss() }
                    .buttonStyle(PullActionStyle(.secondary))
                    .keyboardShortcut(.cancelAction)
                Button("Open Pull Request") {
                    guard let link else { return }
                    open(link)
                    dismiss()
                }
                .buttonStyle(PullActionStyle(.primary))
                .keyboardShortcut(.defaultAction)
                .disabled(link == nil)
            }
        }
        .padding(zoom(20))
        .frame(width: zoom(440))
    }
}

private struct PullBrowser: View {
    @Environment(PullMonitor.self) private var pullMonitor
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(GitHubAccount.self) private var account
    let api: GitHubAPI
    let login: String
    let session: BrowserSession
    let remotes: [GitHubRepository]
    let branch: String
    let root: URL
    let didMerge: (String) -> Void
    @Binding var showsInbox: Bool
    @State private var filter = "open"
    @State private var order = PullRequestOrder.updated
    @State private var reviewFilter = PullReviewFilter.any
    @State private var search = ""
    @State private var expanded = false
    @State private var results: InboxResults?
    @State private var selections: [String: Selection]
    @State private var completedRequest: Request?
    @State private var pageFailure: PageFailure?
    @State private var revision = 0
    @State private var requestedPage = 1
    @State private var detailRevision = 0
    @State private var creating = false
    @State private var inboxWidth: CGFloat = 280
    @State private var draggingInboxWidth: CGFloat?
    @State private var scrollAnchor: Int?
    @State private var refreshAnchor: Int?
    @State private var restoration: ScrollRestoration?
    @FocusState private var focusedPull: Int?
    @State private var closeTarget: Int?
    @State private var closingNumber: Int?
    @State private var closeError: String?

    init(api: GitHubAPI, login: String, session: BrowserSession, remotes: [GitHubRepository], branch: String, root: URL,
         showsInbox: Binding<Bool>, linkedNumber: Int?, didMerge: @escaping (String) -> Void) {
        self.api = api
        self.login = login
        self.session = session
        self.remotes = remotes
        self.branch = branch
        self.root = root
        self.didMerge = didMerge
        _showsInbox = showsInbox
        _selections = State(initialValue: linkedNumber.map { ["open": .linked($0)] } ?? [:])
    }

    private struct Scope: Equatable {
        let state: String
        let order: PullRequestOrder
        let search: String
        let review: PullReviewFilter

        var hasCriteria: Bool { !search.isEmpty || review != .any }
    }

    private struct Request: Equatable {
        let session: BrowserSession
        let scope: Scope
        let revision: Int
        let page: Int
    }

    private enum Selection {
        case automatic, selected(Int), linked(Int), excluded(Int)

        var number: Int? {
            switch self {
            case .selected(let number), .linked(let number): number
            case .automatic, .excluded: nil
            }
        }
    }

    private var repo: GitHubRepository { session.repo }

    private var scope: Scope {
        Scope(state: filter, order: order,
              search: String(search.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160)), review: reviewFilter)
    }

    private var request: Request {
        Request(session: session, scope: scope, revision: revision, page: requestedPage)
    }

    private var visibleResults: InboxResults? { results?.scope == scope ? results : nil }
    private var visibleRows: [PullRequestSummary] { visibleResults?.rows ?? [] }
    private var loading: Bool { completedRequest != request }
    private var selection: Selection {
        get { selections[filter] ?? .automatic }
        nonmutating set { selections[filter] = newValue }
    }

    private func changeScope(_ change: () -> Void) {
        let previous = scope
        change()
        guard scope != previous else { return }
        scrollAnchor = nil
        refreshAnchor = nil
        focusedPull = nil
        requestPage()
    }

    private func requestPage(_ page: Int = 1) {
        requestedPage = page
        revision += 1
    }

    private func refreshInbox() {
        pullMonitor.refresh()
        refreshAnchor = refreshAnchor ?? scrollAnchor
        requestPage()
    }

    var body: some View {
        let current = request
        GeometryReader { geometry in
            let available = geometry.size.width / zoom.scale
            let minimum = min(274, max(168, available - 238))
            let maximum = max(minimum, min(500, available - 460))
            let width = min(max(draggingInboxWidth ?? inboxWidth, minimum), maximum)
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
        .animation(WorkspaceMotion.panel(reduceMotion: reduceMotion), value: showsInbox)
        .animation(WorkspaceMotion.panel(reduceMotion: reduceMotion), value: expanded)
        .task(id: current) { await load(current) }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let closeError {
                HStack(spacing: zoom(8)) {
                    Text(closeError).font(zoom.font(.callout)).foregroundStyle(theme.pull.amber).textSelection(.enabled)
                    Spacer(minLength: zoom(8))
                    Button("Dismiss") { self.closeError = nil }
                        .buttonStyle(PullActionStyle(.secondary))
                }
                .padding(zoom(10))
                .background(theme.pull.inset)
            }
        }
        .workspaceConfirmation(item: $closeTarget) { number in
            WorkspaceDecision(title: "Close pull request #\(number)?",
                              message: "GitHub will close this pull request without merging it.", icon: "xmark.circle",
                              actions: [.init(title: "Close Pull Request", destructive: true) {
                                  Task { await closePull(number) }
                              }])
        }
        .workspaceSheet(isPresented: $creating) {
            NewPullRequestView(api: api, repo: repo, repos: remotes, localBranch: branch) { created in
                pullMonitor.refresh()
                filter = "open"
                reviewFilter = .any
                search = ""
                selection = .linked(created.number)
                expanded = false
                scrollAnchor = nil
                refreshAnchor = nil
                requestPage()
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
        if let selected = selection.number {
            PullDetailView(api: api, repo: repo, number: selected, login: login, refresh: detailRevision,
                           closing: closingNumber == selected, didSubmitReview: refreshInbox,
                           requestClose: { requestClosing(selected) },
                           didMerge: { pull in
                               guard session.account == account.generation else { return }
                               didMerge("Merged #\(pull.number) into \(repo.id):\(pull.base.refName)")
                               detailRevision += 1
                               refreshInbox()
                           })
                .id(selected)
        } else if case .excluded(let number) = selection {
            ContentUnavailableView("Pull request #\(number) is no longer in these results", systemImage: "line.3.horizontal.decrease",
                                   description: Text("Select another pull request to continue reviewing."))
                .frame(maxWidth: .infinity)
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
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: columns ? 0 : zoom(2)) {
                        ForEach(visibleRows) { pull in
                            inboxRow(pull, columns: columns)
                                .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { key in
                                    moveSelection(from: pull.number, by: key.key == .upArrow ? -1 : 1, using: proxy)
                                }
                        }
                        listMessage
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, zoom(columns ? 18 : 8))
                    .padding(.vertical, zoom(5))
                }
                .scrollPosition(id: $scrollAnchor, anchor: .top)
                .accessibilityIdentifier("pull-request-inbox")
                .task(id: restoration) {
                    guard let target = restoration else { return }
                    // Let the retry footer leave the lazy stack before restoring its position.
                    await Task.yield()
                    guard !Task.isCancelled, target.revision == revision,
                          visibleResults?.contains(target.number) == true else { return }
                    proxy.scrollTo(target.number, anchor: .top)
                }
            }
            Divider()
            inboxFooter
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(theme.pull.rail)
    }

    private var inboxFooter: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(root.path, forType: .string)
        } label: {
            HStack(spacing: zoom(6)) {
                Label(root.lastPathComponent, systemImage: "folder")
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                listCount
            }
            .font(zoom.font(.caption))
            .padding(.horizontal, zoom(12)).padding(.vertical, zoom(8))
            .contentShape(Rectangle())
        }
        .buttonStyle(PullControlStyle(.plain)).foregroundStyle(.secondary)
        .help("Copy repository path")
        .accessibilityLabel("Copy repository path")
    }

    private func inboxRow(_ pull: PullRequestSummary, columns: Bool) -> some View {
        PullInboxRow(pull: pull, review: visibleResults?.reviews[pull.number], columns: columns,
                     selected: selection.number == pull.number, closing: closingNumber == pull.number) {
            openPull(pull.number)
        }
        .focusable()
        .focused($focusedPull, equals: pull.number)
        .onKeyPress(keys: [.space, .return], phases: .down) { _ in
            openPull(pull.number)
            return .handled
        }
        .contextMenu {
            if pull.state == "open" {
                Button(role: .destructive) { requestClosing(pull.number) } label: {
                    Label("Close pull request…", systemImage: "xmark.circle")
                }
                .disabled(closingNumber != nil)
            }
        }
    }

    private func openPull(_ number: Int) {
        selection = .selected(number)
        focusedPull = number
        expanded = false
    }

    private func moveSelection(from number: Int, by offset: Int, using proxy: ScrollViewProxy) -> KeyPress.Result {
        let numbers = visibleRows.map(\.number)
        guard let index = numbers.firstIndex(of: number), numbers.indices.contains(index + offset) else { return .handled }
        let target = numbers[index + offset]
        selection = .selected(target)
        proxy.scrollTo(target)
        focusedPull = target
        return .handled
    }

    private var inboxControls: some View {
        VStack(spacing: zoom(7)) {
            HStack(spacing: zoom(8)) {
                statePicker
                Spacer(minLength: 0)
                listActions
            }
            HStack(spacing: zoom(10)) {
                searchField
                if expanded { inboxFilters }
            }
            if !expanded { inboxFilters }
            if scope.hasCriteria {
                Button("Clear Search and Filters") {
                    changeScope {
                        search = ""
                        reviewFilter = .any
                    }
                }
                .buttonStyle(.link).tint(theme.conversation.accentText)
                .font(.conversation(size: zoom(11.5)))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, zoom(10)).padding(.vertical, zoom(9))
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
                    changeScope { reviewFilter = filter }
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
        Picker("Status", selection: Binding(get: { filter }, set: { value in changeScope { filter = value } })) {
            Text("Open").tag("open")
            Text("Closed").tag("closed")
        }
        .pickerStyle(.segmented).labelsHidden().controlSize(.small).frame(maxWidth: zoom(132))
    }

    private var searchField: some View {
        HStack(spacing: zoom(8)) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search pull requests", text: Binding(get: { search }, set: { value in changeScope { search = value } }))
                .textFieldStyle(.plain)
                .accessibilityLabel("Search pull requests")
                .help("Search titles, @author, or #number")
            if !search.isEmpty {
                inboxButton("Clear search", icon: "xmark.circle.fill") { changeScope { search = "" } }
            }
        }
        .font(zoom.font(.caption))
        .padding(.horizontal, zoom(8)).padding(.vertical, zoom(5))
        .background(theme.pull.inset, in: RoundedRectangle(cornerRadius: zoom(6)))
        .overlay { RoundedRectangle(cornerRadius: zoom(6)).strokeBorder(theme.pull.stroke).allowsHitTesting(false) }
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort pull requests", selection: Binding(get: { order }, set: { value in changeScope { order = value } })) {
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
                refreshInbox()
                detailRevision += 1
            }
            if remotes.contains(repo) {
                inboxButton("New PR", icon: "plus") { creating = true }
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
        .buttonStyle(PullControlStyle(.toolbar)).fixedSize()
        .accessibilityLabel(expanded ? "Return to split view" : "Expand pull request list")
        .help(expanded ? "Return to split view" : "Expand pull request list")
    }

    @ViewBuilder
    private var listCount: some View {
        if !visibleRows.isEmpty {
            let count = visibleRows.count
            Text(visibleResults?.nextPage == nil ? (count == 1 ? "1 pull request" : "\(count) pull requests") : "\(count) loaded")
                .font(zoom.font(.caption).monospacedDigit()).foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func inboxButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: icon, action: action)
            .labelStyle(.iconOnly).buttonStyle(PullControlStyle(.toolbar))
            .foregroundStyle(.secondary)
            .help(title).accessibilityLabel(title)
    }

    private var columnHeadings: some View {
        HStack(spacing: zoom(16)) {
            Text("Pull request").frame(maxWidth: .infinity, alignment: .leading)
            Text("Author").frame(width: zoom(PullInboxRow.authorWidth), alignment: .leading)
            Text("Last activity").frame(width: zoom(PullInboxRow.dateWidth), alignment: .leading)
            Text("Review state").frame(width: zoom(PullInboxRow.statusWidth), alignment: .leading)
        }
        .font(zoom.font(.caption).weight(.semibold)).foregroundStyle(.secondary)
        .padding(.horizontal, zoom(30)).padding(.vertical, zoom(9))
        .background(theme.pull.inset)
    }

    @ViewBuilder
    private var listMessage: some View {
        if loading {
            ProgressView(loadingTitle).controlSize(.small).padding(zoom(12))
        } else if let pageFailure {
            loadFailureMessage(pageFailure)
        } else {
            if visibleResults?.unavailableReviews.isEmpty == false {
                VStack(spacing: zoom(6)) {
                    Text("Some review statuses are unavailable.")
                        .font(zoom.font(.caption)).foregroundStyle(theme.pull.amber)
                    Button("Retry review status", action: refreshInbox)
                        .buttonStyle(.link).tint(theme.conversation.accentText)
                        .font(.conversation(size: zoom(11.5)))
                }
                .padding(zoom(12))
            }
            if let next = visibleResults?.nextPage {
                if visibleRows.isEmpty && scope.hasCriteria {
                    // Keep filtered searches bounded when there's nothing to scroll.
                    Button("Search more pull requests") { requestPage(next) }
                        .buttonStyle(PullActionStyle(.secondary))
                        .padding(zoom(12))
                } else {
                    Color.clear.frame(height: 1)
                        .task(id: next) {
                            guard !Task.isCancelled, !loading, pageFailure == nil,
                                  visibleResults?.nextPage == next else { return }
                            requestPage(next)
                        }
                }
            } else if visibleRows.isEmpty && visibleResults?.unavailableReviews.isEmpty == true {
                Label(scope.hasCriteria ? "No matching pull requests" : "No \(filter) pull requests",
                      systemImage: scope.hasCriteria ? "magnifyingglass" : "tray")
                    .font(zoom.font(.callout)).foregroundStyle(.secondary).padding(.vertical, zoom(18))
            }
        }
    }

    private var loadingTitle: String {
        if requestedPage > 1 { return "Loading more pull requests" }
        return visibleResults == nil ? "Loading pull requests" : "Refreshing pull requests"
    }

    private func loadFailureMessage(_ failure: PageFailure) -> some View {
        let firstPageTitle = visibleResults == nil ? "Couldn’t load pull requests" : "Couldn’t refresh pull requests"
        let title = failure.page > 1 ? "Couldn’t load more pull requests" : firstPageTitle
        return VStack(alignment: .leading, spacing: zoom(6)) {
            Label(title, systemImage: "exclamationmark.circle").font(zoom.font(.callout).weight(.medium))
            Text(failure.message).font(zoom.font(.caption)).foregroundStyle(.secondary).textSelection(.enabled)
            Button("Retry") { requestPage(failure.page) }
                .buttonStyle(PullActionStyle(.secondary))
        }
        .padding(zoom(12))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct PageFailure {
        let page: Int
        let message: String
        let partial: InboxResults?
    }

    private struct ScrollRestoration: Equatable {
        let revision: Int
        let number: Int
    }

    private struct InboxResults {
        let scope: Scope
        var rows: [PullRequestSummary] = []
        var reviews: [Int: PersonalPullReview] = [:]
        var unavailableReviews: Set<Int> = []
        var lastPage = 0
        var nextPage: Int?

        mutating func append(_ page: GitHubAPI.Page, number: Int, statuses: [Int: PersonalPullReview]) {
            var seen = Set(rows.map(\.number))
            for item in page.items {
                let review = statuses[item.number]
                reviews[item.number] = review ?? reviews[item.number]
                if review != nil {
                    unavailableReviews.remove(item.number)
                } else if reviews[item.number] == nil {
                    unavailableReviews.insert(item.number)
                }
                if scope.review.includes(reviews[item.number]), seen.insert(item.number).inserted {
                    rows.append(item)
                }
            }
            lastPage = number
            nextPage = page.more ? number + 1 : nil
        }

        func contains(_ number: Int) -> Bool {
            rows.contains { $0.number == number }
        }
    }

    private func load(_ incoming: Request) async {
        guard isCurrent(incoming) else { return }
        let previous = visibleResults
        var updated = startingResults(for: incoming, previous: previous)
        var page = incoming.page
        do {
            if incoming.page == 1, !incoming.scope.search.isEmpty, previous == nil {
                try await Task.sleep(for: .milliseconds(350))
            }
            while isCurrent(incoming) {
                let result = try await api.pulls(repo, state: incoming.scope.state, order: incoming.scope.order,
                                                 search: incoming.scope.search, page: page)
                guard isCurrent(incoming) else { return }
                let numbers = Set(result.items.map(\.number)).sorted()
                let statuses = (try? await api.personalReviews(repo, numbers: numbers, login: login)) ?? [:]
                guard isCurrent(incoming) else { return }
                updated.append(result, number: page, statuses: statuses)
                guard let next = updated.nextPage, shouldContinue(updated, request: incoming, previous: previous) else {
                    finishLoad(incoming, results: updated)
                    return
                }
                page = next
            }
        } catch {
            guard isCurrent(incoming) else { return }
            let partial = updated.lastPage == 0 ? nil : updated
            let failure = PageFailure(page: page, message: error.localizedDescription, partial: partial)
            let canPublishPrefix = updated.lastPage > (previous?.lastPage ?? 0)
            finishLoad(incoming, results: canPublishPrefix ? partial : nil, failure: failure)
        }
    }

    private func startingResults(for incoming: Request, previous: InboxResults?) -> InboxResults {
        if incoming.page > 1 {
            if let partial = pageFailure?.partial, partial.scope == incoming.scope, partial.nextPage == incoming.page {
                return partial
            }
            if let previous { return previous }
        }
        return InboxResults(scope: incoming.scope)
    }

    private func shouldContinue(_ updated: InboxResults, request: Request, previous: InboxResults?) -> Bool {
        // Rebuild the loaded window together so an existing scroll target stays in the list.
        if updated.lastPage < (previous?.lastPage ?? 0) { return true }
        guard updated.lastPage < request.page + 2 else { return false }
        if let refreshAnchor, !updated.contains(refreshAnchor) { return true }
        if case .selected(let number) = selection, !updated.contains(number), request.page == 1 { return true }
        return updated.rows.isEmpty && updated.unavailableReviews.isEmpty
    }

    private func isCurrent(_ incoming: Request) -> Bool {
        !Task.isCancelled && incoming == request && incoming.session.account == account.generation
    }

    private func finishLoad(_ incoming: Request, results updated: InboxResults?, failure: PageFailure? = nil) {
        pageFailure = failure
        completedRequest = incoming
        guard let updated else { return }
        results = updated
        restoreScroll(in: updated, revision: incoming.revision)
        updateSelection(in: updated)
    }

    private func restoreScroll(in updated: InboxResults, revision: Int) {
        guard let refreshAnchor else { return }
        if let index = updated.rows.firstIndex(where: { $0.number == refreshAnchor }) {
            self.refreshAnchor = nil
            // Re-aligning a row already at the top hides a partially visible row above it.
            guard scrollAnchor != refreshAnchor else { return }
            // After scrolling down to Retry, include the selection if it borders the anchor.
            let includeSelection = index > 0 && updated.rows[index - 1].number == selection.number
            let target = includeSelection ? updated.rows[index - 1].number : refreshAnchor
            restoration = ScrollRestoration(revision: revision, number: target)
        } else if updated.nextPage == nil && !updated.unavailableReviews.contains(refreshAnchor) {
            self.refreshAnchor = nil
        }
    }

    private func updateSelection(in updated: InboxResults) {
        switch selection {
        case .automatic:
            if let first = updated.rows.first { selection = .selected(first.number) }
        case .linked(let number):
            if updated.contains(number) { selection = .selected(number) }
        case .selected(let number):
            if !updated.contains(number), updated.nextPage == nil, !updated.unavailableReviews.contains(number) {
                selection = .excluded(number)
            }
        case .excluded:
            break
        }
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
            guard session.account == account.generation else { return }
            if selection.number == number { detailRevision += 1 }
            refreshInbox()
        } catch {
            closeError = error.localizedDescription
        }
    }

}

private struct PullInboxRow: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let authorWidth: CGFloat = 132
    static let dateWidth: CGFloat = 96
    static let statusWidth: CGFloat = 155

    let pull: PullRequestSummary
    let review: PersonalPullReview?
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
            RoundedRectangle(cornerRadius: zoom(7))
                .fill(selected ? Color.primary.opacity(0.09) : Color.primary.opacity(hovering ? 0.045 : 0))
        }
        .overlay(alignment: .bottom) {
            if columns && !selected { Divider().padding(.horizontal, zoom(11)) }
        }
        .onHover { hovering = $0 }
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: hovering)
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: selected)
        .accessibilityLabel("\(pull.title), #\(pull.number), \(pull.author), \(activityDescription), \(pull.status.rawValue)")
        .accessibilityIdentifier("pull-request-\(pull.number)")
        .accessibilityValue(reviewAccessibilityValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(pull.title)
    }

    private var tableRow: some View {
        HStack(spacing: zoom(16)) {
            VStack(alignment: .leading, spacing: zoom(5)) {
                title
                number
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            author.frame(width: zoom(Self.authorWidth), alignment: .leading)
            date.frame(width: zoom(Self.dateWidth), alignment: .leading)
            reviewState.frame(width: zoom(Self.statusWidth), alignment: .leading)
        }
        .padding(.horizontal, zoom(12)).padding(.vertical, zoom(9))
        .contentShape(Rectangle())
    }

    private var compactRow: some View {
        HStack(alignment: .top, spacing: zoom(7)) {
            Circle()
                .fill(review?.requested == true ? theme.pull.blue : .clear)
                .frame(width: zoom(5.5), height: zoom(5.5))
                .padding(.top, zoom(5))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: zoom(4)) {
                HStack(alignment: .firstTextBaseline, spacing: zoom(7)) {
                    title
                    Spacer(minLength: 0)
                    number.fixedSize()
                }
                HStack(spacing: zoom(8)) {
                    AuthorAvatar(name: pull.author, size: 16)
                    Text(AuthorAvatar.displayName(for: pull.author))
                        .font(zoom.font(.caption)).foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    date.fixedSize()
                }
                if pull.status != .open || closing || review?.outcome != nil || review?.requested == true {
                    reviewState
                }
            }
        }
        .padding(.horizontal, zoom(9)).padding(.vertical, zoom(7))
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var reviewState: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: zoom(5)) { reviewLabels }
                .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: zoom(5)) { reviewLabels }
        }
    }

    @ViewBuilder
    private var reviewLabels: some View {
        if pull.status != .open { PullStatus(status: pull.status) }
        if closing { Text("Closing…").font(zoom.font(.caption)).actionGlimmer() }
        if let review {
            if let outcome = review.outcome {
                let (icon, color): (String, Color) = switch outcome {
                case .approved: ("checkmark.circle.fill", theme.pull.mint)
                case .changesRequested: ("exclamationmark.bubble.fill", theme.pull.amber)
                case .commented: ("text.bubble.fill", theme.pull.blue)
                case .dismissed: ("arrow.uturn.backward.circle", Color.secondary)
                }
                reviewLabel(outcome == .changesRequested ? "Changes Requested" : outcome.title, icon: icon, tint: color)
            }
            if review.requested {
                reviewLabel("Requested", icon: "bell", tint: theme.pull.violet)
                    .help("GitHub has requested your review")
            } else if review.outcome == nil {
                Text("No review from me").font(zoom.font(.caption)).foregroundStyle(.secondary)
            }
        } else {
            Text("Review status unavailable").font(zoom.font(.caption)).foregroundStyle(.secondary)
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
            .font(.system(size: zoom(columns ? 14 : 12.5), weight: selected || columns ? .semibold : .medium))
            .foregroundStyle(.primary).lineLimit(2)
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

    private var activityDate: Date? { pull.updatedAt ?? pull.createdAt }
    private var dateText: String { activityDate?.formatted(date: .abbreviated, time: .omitted) ?? "—" }
    private var activityDescription: String { activityDate == nil ? "Last activity unavailable" : "Last activity \(dateText)" }

    private var date: some View {
        Text(dateText)
            .font(.system(size: zoom(11), weight: .medium).monospacedDigit())
            .foregroundStyle(.secondary)
            .help(activityDate.map { "Last activity " + $0.formatted(date: .complete, time: .shortened) }
                  ?? "Last activity unavailable")
    }
}
