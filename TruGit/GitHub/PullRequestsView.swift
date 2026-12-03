import SwiftUI

struct PullRequestsView: View {
    @Environment(\.appTheme) private var theme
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
            HStack(spacing: 12) {
                inboxVisibilityButton
                Divider().frame(height: 20)
                Button(action: back) { Label("Back to graph", systemImage: "chevron.left") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                Divider().frame(height: 20)
                Label("Pull requests", systemImage: "arrow.triangle.pull")
                    .font(.system(size: 16, weight: .semibold))
                if availableRepos.count > 1 {
                    Picker("GitHub repository", selection: repositorySelection) {
                        ForEach(availableRepos) { Text($0.id).tag(Optional($0)) }
                    }.labelsHidden().fixedSize()
                } else if let activeRepo {
                    Text(activeRepo.id).font(.callout.monospaced()).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 8)
                Button("Open PR Link…", systemImage: "link") { enteringLink = true }
                    .buttonStyle(.borderless)
                    .help("Open a GitHub pull request from its URL")
                    .disabled(account.client == nil)
                Button {
                    settingsSection = .github
                    openSettings()
                } label: {
                    Label(account.login.isEmpty ? "Account" : account.login, systemImage: "person.crop.circle")
                }.buttonStyle(.plain).help("GitHub account settings")
            }.padding(.horizontal, 16).frame(height: 48).background(theme.pull.rail)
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
                        GitHubAccountView().frame(maxWidth: .infinity).padding(.vertical, 32)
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
            .zoomAppDialog()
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
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    let open: (PullRequestLink) -> Void

    var body: some View {
        let link = PullRequestLink(url)
        VStack(alignment: .leading, spacing: 14) {
            Text("Open Pull Request Link").font(.headline)
            VStack(alignment: .leading, spacing: 5) {
                Text("GitHub pull request URL").font(.callout)
                TextField("GitHub pull request URL", text: $url, prompt: Text("https://github.com/owner/repo/pull/123"))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("pull-request-url")
                if !url.isEmpty && link == nil {
                    Text("Enter a link to a pull request on github.com.")
                        .font(.caption).foregroundStyle(.secondary)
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
        .padding(20)
        .frame(width: 440)
    }
}

struct PullBrowser: View {
    @Environment(\.appTheme) private var theme
    let api: GitHubAPI
    let login: String
    let repo: GitHubRepository
    let remotes: [GitHubRepository]
    let branch: String
    @Binding var showsInbox: Bool
    @State private var filter = "open"
    @State private var order = PullRequestOrder.updated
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
    }

    private struct Request: Equatable {
        let scope: Scope
        let revision: Int
        let page: Int

        func next() -> Self { Self(scope: scope, revision: revision, page: page + 1) }
    }

    private var scope: Scope {
        Scope(state: filter, order: order, search: String(search.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160)))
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
            let maximum = max(minimum, min(500, geometry.size.width - 460))
            let width = min(draggingInboxWidth ?? inboxWidth, maximum)
            let fullList = showsInbox && expanded
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    if showsInbox && !fullList {
                        Spacer().frame(width: width + 8)
                    }
                    detail
                }
                .opacity(fullList ? 0 : 1)
                .accessibilityHidden(fullList)
                .allowsHitTesting(!fullList)

                if showsInbox {
                    HStack(spacing: 0) {
                        inbox(columns: fullList)
                            .frame(width: fullList ? geometry.size.width : width)
                        if !fullList {
                            inboxDivider(width: width, limits: minimum...maximum)
                                .frame(width: 8)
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
        .sheet(isPresented: $creating) {
            NewPullRequestView(api: api, repo: repo, repos: remotes, localBranch: branch) { created in
                preferred = created.number
                filter = "open"
                search = ""
                expanded = false
                revision += 1
            }
            .zoomAppDialog()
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
            PullDetailView(api: api, repo: repo, number: selected, login: login, refresh: detailRevision) { number in
                if filter == "open" { rows.removeAll { $0.number == number } }
                revision += 1
            }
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
                LazyVStack(spacing: 0) {
                    ForEach(visibleRows) { pull in
                        PullInboxRow(pull: pull, order: order, columns: columns, selected: selected == pull.number) {
                            selected = pull.number
                            expanded = false
                        }
                    }
                    listMessage
                }
                .padding(.horizontal, columns ? 18 : 8)
                .padding(.vertical, 5)
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(theme.pull.rail)
    }

    @ViewBuilder
    private var inboxControls: some View {
        if expanded {
            HStack(spacing: 12) {
                statePicker
                searchField.frame(maxWidth: 360)
                sortPicker.fixedSize()
                Spacer(minLength: 4)
                listCount
                listModeButton
                listActions
            }
            .padding(.horizontal, 19).padding(.vertical, 12)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    statePicker
                    Spacer(minLength: 0)
                    listActions
                }
                searchField
                HStack {
                    listModeButton
                    Spacer(minLength: 4)
                    sortPicker
                }
            }
            .padding(12)
        }
    }

    private var statePicker: some View {
        Picker("Status", selection: $filter) {
            Text("Open").tag("open")
            Text("Closed").tag("closed")
        }
        .pickerStyle(.segmented).labelsHidden().frame(width: 132)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search title, @author, or #number", text: $search)
                .textFieldStyle(.plain)
                .accessibilityLabel("Search pull requests")
            if !search.isEmpty {
                inboxButton("Clear search", icon: "xmark.circle.fill") { search = "" }
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 8)
        .background(theme.pull.inset, in: RoundedRectangle(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(theme.pull.stroke).allowsHitTesting(false) }
    }

    private var sortPicker: some View {
        Picker("Sort pull requests", selection: $order) {
            ForEach(PullRequestOrder.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .labelsHidden().controlSize(.small)
    }

    private var listActions: some View {
        HStack(spacing: 8) {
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
            Label(expanded ? "Split view" : "Full list",
                  systemImage: expanded ? "rectangle.split.2x1" : "arrow.up.left.and.arrow.down.right")
                .font(.caption.weight(.medium))
        }
        .buttonStyle(.borderless).fixedSize()
        .accessibilityLabel(expanded ? "Return to split view" : "Expand pull request list")
    }

    @ViewBuilder
    private var listCount: some View {
        if !visibleRows.isEmpty {
            let count = visibleRows.count
            Text(nextPage == nil ? (count == 1 ? "1 pull request" : "\(count) pull requests") : "\(count) loaded")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func inboxButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: icon, action: action)
            .labelStyle(.iconOnly).buttonStyle(.plain)
            .foregroundStyle(.secondary).padding(2)
            .help(title).accessibilityLabel(title)
    }

    private var columnHeadings: some View {
        HStack(spacing: 16) {
            Text("Pull request").frame(maxWidth: .infinity, alignment: .leading)
            Text("Author").frame(width: PullInboxRow.authorWidth, alignment: .leading)
            Text(order.dateHeading).frame(width: PullInboxRow.dateWidth, alignment: .leading)
            Text("Status").frame(width: PullInboxRow.statusWidth, alignment: .leading)
        }
        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        .padding(.horizontal, 30).padding(.vertical, 9)
        .background(theme.pull.inset)
    }

    @ViewBuilder
    private var listMessage: some View {
        if let error {
            Text(error).font(.caption).foregroundStyle(theme.pull.amber)
                .textSelection(.enabled).padding(12)
        } else if loading {
            ProgressView().controlSize(.small).padding(12)
        } else if visibleRows.isEmpty {
            Label(scope.search.isEmpty ? "No \(filter) pull requests" : "No matching \(filter) pull requests",
                  systemImage: scope.search.isEmpty ? "tray" : "magnifyingglass")
                .font(.callout).foregroundStyle(.secondary).padding(.vertical, 18)
        } else if let nextPage, nextPage.scope == scope, nextPage.revision == revision {
            Button("Load more") { requestedPage = nextPage }
                .padding(12)
        }
    }

    private func load(_ request: Request) async {
        let incoming = request.scope
        let previousScope = loadedScope
        let replaced = previousScope != incoming
        loading = true
        error = nil
        if replaced {
            if let previousScope, previousScope.state != incoming.state { selected = nil }
            rows = []
            nextPage = nil
        }
        do {
            if replaced && !incoming.search.isEmpty { try await Task.sleep(for: .milliseconds(350)) }
            let result = try await api.pulls(repo, state: incoming.state, order: incoming.order,
                                             search: incoming.search, page: request.page)
            try Task.checkCancellation()
            var existing = request.page == 1 ? [] : Set(rows.map(\.number))
            let newRows = result.items.filter { existing.insert($0.number).inserted }
            rows = request.page == 1 ? newRows : rows + newRows
            loadedScope = incoming
            nextPage = result.more ? request.next() : nil
            if let preferred {
                selected = preferred
                self.preferred = nil
            } else if selected == nil || (previousScope != nil && replaced && !rows.contains(where: { $0.number == selected })) {
                selected = rows.first?.number
            }
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
        if !Task.isCancelled { loading = false }
    }
}

private struct PullInboxRow: View {
    @Environment(\.appTheme) private var theme
    static let authorWidth: CGFloat = 180
    static let dateWidth: CGFloat = 118
    static let statusWidth: CGFloat = 74

    let pull: PullRequestSummary
    let order: PullRequestOrder
    let columns: Bool
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            if columns { tableRow } else { compactRow }
        }
        .buttonStyle(.plain)
        .background(selected ? theme.pull.blue.opacity(0.13) : hovering ? theme.pull.surface : .clear,
                    in: RoundedRectangle(cornerRadius: 6))
        .overlay(alignment: .leading) {
            if selected { Capsule().fill(theme.pull.blue).frame(width: 3).padding(.vertical, 7) }
        }
        .overlay(alignment: .bottom) {
            if !selected { Divider().padding(.horizontal, 11) }
        }
        .onHover { hovering = $0 }
        .accessibilityLabel("\(pull.title), #\(pull.number), \(pull.author), \(order.dateHeading) \(dateText), \(pull.status.rawValue)")
        .accessibilityIdentifier("pull-request-\(pull.number)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(pull.title)
    }

    private var tableRow: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                title
                number
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            author.frame(width: Self.authorWidth, alignment: .leading)
            date.frame(width: Self.dateWidth, alignment: .leading)
            PullStatus(status: pull.status).frame(width: Self.statusWidth, alignment: .leading)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private var compactRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            title
            HStack(spacing: 6) {
                author
                Spacer(minLength: 0)
                date.fixedSize()
            }
            HStack(spacing: 7) {
                number
                PullStatus(status: pull.status)
            }
        }
        .padding(.horizontal, 11).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var title: some View {
        Text(pull.title)
            .font(.system(size: columns ? 15 : 14, weight: .semibold))
            .foregroundStyle(.primary).lineLimit(columns ? 2 : 3)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var number: some View {
        Text("#\(pull.number)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
    }

    private var author: some View {
        HStack(spacing: 6) {
            PullAvatar(name: pull.author, size: 18)
            Text(pull.author).lineLimit(1).truncationMode(.tail)
        }
        .font(.system(size: 12, weight: .medium))
        .help(pull.author)
    }

    private var dateText: String {
        pull.date(for: order)?.formatted(date: .abbreviated, time: .omitted) ?? "—"
    }

    private var date: some View {
        Text(dateText)
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(.secondary)
            .help(pull.date(for: order).map { order.dateHeading + " " + $0.formatted(date: .complete, time: .shortened) }
                  ?? order.dateHeading + " date unavailable")
    }
}
