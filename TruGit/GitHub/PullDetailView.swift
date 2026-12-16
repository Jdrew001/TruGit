import SwiftUI

struct PullDetailView: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let threadsPerPage = 25

    let api: GitHubAPI
    let repo: GitHubRepository
    let number: Int
    let login: String
    let refresh: Int
    let closing: Bool
    let didSubmitReview: () -> Void
    let requestClose: () -> Void
    let didMerge: (GitHubPull) -> Void
    @Environment(\.openURL) private var openURL
    @State private var showingActions = false
    @FocusState private var actionsFocused: Bool
    @State private var mergeTarget: PullMergeTarget?
    @State private var pull: GitHubPull?
    @State private var permissions: PullActionPermissions?
    @State private var loadedSummary: Refresh?
    @State private var summaryError: String?
    @State private var conversation = PullConversation(threads: [])
    @State private var conversationPage = 0
    @State private var loadedConversation: Refresh?
    @State private var loadedFiles: Refresh?
    @State private var renderCache = PullRenderCache()
    @Environment(\.hangMonitor) private var hangMonitor
    private var hasLoadedConversation: Bool { loadedConversation != nil }
    private var hasLoadedFiles: Bool { loadedFiles != nil }
    @State private var submittedReviews: [String: PullActivity] = [:]
    @State private var revealedReview: String?
    @State private var files: [ReviewFile] = []
    @State private var selectedFile: String?
    @State private var showFiles = true
    @State private var message = ""
    @State private var reviewTarget: ReviewTarget?
    @State private var filesHeaderHeight: CGFloat = 0
    @State private var conversationHeaderHeight: CGFloat = 0
    @State private var sendingReview = false
    @State private var replyTo: PullActivity?
    @State private var preview = false
    @FocusState private var composing: Bool
    @State private var reviewedCount = 0
    @State private var sending = false
    @State private var loading = true
    @State private var revision = 0
    @State private var error: String?
    @State private var commentError: String?

    private var refreshRequest: Refresh { Refresh(refresh: refresh, revision: revision) }
    private var panelRequest: DetailQuery { DetailQuery(refresh: refreshRequest, files: showFiles) }

    var body: some View {
        let summary = refreshRequest
        let panel = panelRequest
        VStack(alignment: .leading, spacing: 0) {
            if pull == nil { errorBanner }
            if loadedSummary != summary && pull == nil && summaryError == nil {
                ProgressView("Loading pull request…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let pull { detailPanes(pull) }
        }
        .frame(minWidth: zoom(230), maxWidth: .infinity, maxHeight: .infinity)
        .workspaceSheet(item: $mergeTarget) { target in
            PullMergeSheet(api: api, repo: repo, target: target,
                           refresh: { revision += 1 }, merged: { didMerge(target.pull) })
                .appZoomTypography()
        }
        .task(id: summary) { await loadSummary(summary) }
        .task(id: panel) { await load(panel) }
        .onChange(of: showFiles) { _, files in
            hangMonitor?.record(files ? nil : .loading)
        }
        .onDisappear { hangMonitor?.record(nil) }
    }

    @ViewBuilder
    private var errorBanner: some View {
        if let error = summaryError ?? error {
            HStack {
                Text(error).font(zoom.font(.callout)).foregroundStyle(theme.pull.amber).textSelection(.enabled)
                Spacer()
                Button("Reload") { revision += 1 }
                    .buttonStyle(PullActionStyle(.secondary))
            }.padding(zoom(8))
        }
    }

    private func detailPanes(_ pull: GitHubPull) -> some View {
        // Each header has its own height. Keep the scroll view below it at
        // a stable size when switching tabs, including while it is hidden.
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                if showFiles {
                    header(pull).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { filesHeaderHeight = $0 }
                } else {
                    Color.clear.frame(height: filesHeaderHeight)
                }
                Divider()
                if showFiles { errorBanner }
                filesPanel
            }
            .accessibilityHidden(showingActions)
            // Only the file pane contributes a PR Actions anchor. Collecting
            // preferences from the timeline forces SwiftUI to resolve lazy rows.
            .overlayPreferenceValue(WorkspaceDropdownAnchors.self) { anchors in
                WorkspaceDropdownHost(active: showingActions ? .actions : nil, anchors: anchors,
                                      dismiss: { setActions(false) }) { _ in actionsDropdown(pull) }
            }
            .transformPreference(WorkspaceDropdownAnchors.self) { $0.removeAll() }
            .opacity(showFiles ? 1 : 0)
            .accessibilityHidden(!showFiles)
            .disabled(!showFiles)
            .allowsHitTesting(showFiles)
            if !showFiles || hasLoadedConversation {
                VStack(alignment: .leading, spacing: 0) {
                    if showFiles {
                        Color.clear.frame(height: conversationHeaderHeight)
                    } else {
                        conversationHeader(pull).onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                            conversationHeaderHeight = $0
                        }
                    }
                    theme.conversation.divider.frame(height: zoom(1))
                    if !showFiles { errorBanner }
                    conversationPanel
                }
                .opacity(showFiles ? 0 : 1)
                .accessibilityHidden(showFiles)
                .disabled(showFiles)
                .allowsHitTesting(!showFiles)
            }
        }
    }

    @ViewBuilder
    private var filesPanel: some View {
        if !files.isEmpty {
            PersonalFileReview(files: files, selection: $selectedFile, login: login,
                               repository: repo.id, number: number, reviewedCount: $reviewedCount)
        } else if showFiles && loading {
            ProgressView("Loading changed files…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if showFiles && error == nil {
            ContentUnavailableView("No changed files", systemImage: "doc")
        }
    }

    private var access: PullActionPermissions? { loadedSummary == refreshRequest ? permissions : nil }
    private var busy: Bool { closing || sending || sendingReview || loading }

    @ViewBuilder
    private var conversationPanel: some View {
        if let pull {
            GeometryReader { bounds in
                let wide = bounds.size.width >= zoom(760)
                HStack(spacing: 0) {
                    conversationFeed(pull, wide: wide)
                    if wide {
                        ScrollView { inspector(pull) }
                            .frame(width: zoom(296))
                            .background(theme.conversation.panel)
                            .overlay(alignment: .leading) { theme.conversation.divider.frame(width: zoom(1)) }
                    }
                }
            }
            .foregroundStyle(theme.conversation.primary)
            .background(theme.conversation.history)
        }
    }

    private func inspector(_ pull: GitHubPull) -> some View {
        PullInspector(api: api, repo: repo, pull: pull, access: access,
                      decisions: conversation.decisions, refreshID: refresh, conversationVisible: !showFiles,
                      busy: busy || error != nil,
                      refresh: { revision += 1 }, merge: { mergeTarget = $0 })
    }

    private func conversationFeed(_ pull: GitHubPull, wide: Bool) -> some View {
        let count = conversation.threads.count
        let lastPage = lastConversationPage(threadCount: count)
        let page = min(conversationPage, lastPage)
        let start = page * Self.threadsPerPage
        let end = min(start + Self.threadsPerPage, count)
        return VStack(spacing: 0) {
            if lastPage > 0 {
                conversationNavigation(range: start..<end, total: count, page: page, lastPage: lastPage)
                Divider()
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: zoom(20)) {
                        if page == 0, let body = pull.body, !body.isEmpty { PullDescriptionCard(pull: pull, cache: renderCache) }
                        timeline(pull, range: start..<end, proxy: proxy)
                        if count == 0 && loading {
                            ProgressView("Loading conversation…").controlSize(.small)
                        }
                        PullCommentComposer(login: login, author: pull.user?.login ?? repo.owner,
                            message: $message, replyingTo: $replyTo, preview: $preview, focus: $composing,
                            sending: sending, error: commentError,
                            close: pull.state == "open" && access?.canClose == true ? requestClose : nil,
                            closing: busy, submit: { Task { await postComment() } })
                            .id("composer")
                        if !wide { inspector(pull) }
                    }
                    .frame(maxWidth: zoom(768))
                    .padding(.horizontal, zoom(24)).padding(.top, zoom(20)).padding(.bottom, zoom(52))
                    .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("pull-request-conversation")
                .onChange(of: reviewLocation, initial: true) { _, location in
                    if let location, (start..<end).contains(location.index) {
                        proxy.scrollTo(location.id, anchor: .top)
                    }
                }
                .id(page)
            }
        }
    }

    private func timeline(_ pull: GitHubPull, range: Range<Int>, proxy: ScrollViewProxy) -> some View {
        LazyVStack(alignment: .leading, spacing: zoom(16)) {
            if range.lowerBound == 0, let count = pull.changedFiles ?? (hasLoadedFiles ? files.count : nil) {
                PullBranchEvent(pull: pull, count: count)
            }
            ForEach(conversation.threads[range]) { thread in
                PullActivityCard(thread: thread, cache: renderCache, author: pull.user?.login, canReply: !sending) { path in
                    selectedFile = path
                    revealedReview = nil
                    showFiles = true
                } reply: { entry in
                    replyTo = entry.path == nil ? nil : entry
                    if let body = entry.body, !body.isEmpty {
                        message = "> " + String(body.prefix(72)) + "…\n\n" + message
                    }
                    preview = false
                    composing = true
                    proxy.scrollTo("composer", anchor: .bottom)
                }
                .id(thread.id)
            }
        }
        .background(alignment: .leading) {
            theme.conversation.divider.frame(width: zoom(1.5)).padding(.vertical, zoom(8)).padding(.leading, zoom(11))
        }
    }

    private struct ReviewLocation: Equatable {
        let id: String
        let index: Int
    }

    private var reviewLocation: ReviewLocation? {
        guard let revealedReview, let index = conversation.threads.firstIndex(where: { $0.id == revealedReview }) else {
            return nil
        }
        return ReviewLocation(id: revealedReview, index: index)
    }

    private func showSubmittedReview(_ review: PullActivity?) {
        if let review {
            submittedReviews[review.key] = review
            revealedReview = review.key
            updateConversation(conversation.includingSubmittedReviews([review]))
        }
        showFiles = false
        revision += 1
        didSubmitReview()
    }

    private func updateConversation(_ conversation: PullConversation) {
        self.conversation = conversation
        if let location = reviewLocation {
            conversationPage = location.index / Self.threadsPerPage
        } else {
            conversationPage = min(conversationPage, lastConversationPage(threadCount: conversation.threads.count))
        }
    }

    private func goToConversationPage(_ page: Int) {
        revealedReview = nil
        conversationPage = page
    }

    private func lastConversationPage(threadCount: Int) -> Int {
        max(0, threadCount - 1) / Self.threadsPerPage
    }

    private func conversationNavigation(range: Range<Int>, total: Int, page: Int, lastPage: Int) -> some View {
        HStack(spacing: zoom(10)) {
            Text("Threads \(range.lowerBound + 1)–\(range.upperBound) of \(total)")
                .font(zoom.font(.caption).monospacedDigit()).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Button("First threads", systemImage: "chevron.left.to.line") { goToConversationPage(0) }
                .help("First threads").disabled(page == 0)
            Button("Previous threads", systemImage: "chevron.left") { goToConversationPage(page - 1) }
                .help("Previous threads").disabled(page == 0)
            Button("Next threads", systemImage: "chevron.right") { goToConversationPage(page + 1) }
                .help("Next threads").disabled(page == lastPage)
            Button("Latest threads", systemImage: "chevron.right.to.line") { goToConversationPage(lastPage) }
                .help("Latest threads").disabled(page == lastPage)
        }
        .labelStyle(.iconOnly).buttonStyle(PullControlStyle(.toolbar)).controlSize(.small)
        .padding(.horizontal, zoom(18)).padding(.vertical, zoom(7)).background(theme.pull.rail)
    }

    private func loadSummary(_ request: Refresh) async {
        guard request == refreshRequest, !Task.isCancelled else { return }
        summaryError = nil
        do {
            async let access = try? api.pullActionPermissions(repo, number)
            let latest = try await api.pull(repo, number)
            guard request == refreshRequest, !Task.isCancelled else { return }
            pull = latest
            let confirmed = await access
            guard request == refreshRequest, !Task.isCancelled else { return }
            permissions = confirmed
            loadedSummary = request
        } catch {
            if request == refreshRequest, !Task.isCancelled { summaryError = error.localizedDescription }
        }
    }

    private func load(_ request: DetailQuery) async {
        guard request == panelRequest, !Task.isCancelled else { return }
        error = nil
        // Both panes stay mounted. Reuse only a completed load from this refresh.
        // Retry, pull refresh and successful writes all advance the refresh key.
        if (request.files ? loadedFiles : loadedConversation) == request.refresh {
            loading = false
            return
        }
        loading = true
        if !request.files { hangMonitor?.record(.loading) }
        do {
            let panel = try await loadPanel(files: request.files)
            guard request == panelRequest, !Task.isCancelled else { return }
            switch panel {
            case .files(let files):
                self.files = files
                loadedFiles = request.refresh
            case .conversation(let conversation):
                loadedConversation = request.refresh
                hangMonitor?.record(.comments)
                if !submittedReviews.isEmpty {
                    let loadedIDs = Set(conversation.threads.map(\.id))
                    submittedReviews = submittedReviews.filter { !loadedIDs.contains($0.key) }
                }
                updateConversation(conversation.includingSubmittedReviews(Array(submittedReviews.values)))
            }
            loading = false
        } catch {
            guard request == panelRequest, !Task.isCancelled else { return }
            self.error = error.localizedDescription
            loading = false
        }
    }

    private func loadPanel(files: Bool) async throws -> Panel {
        if files {
            let loaded = try await api.files(repo, number)
            return .files(await ReviewFile.build(from: loaded))
        }
        let loaded = try await api.activity(repo, number)
        return .conversation(await PullConversation.build(from: loaded))
    }

    private enum Panel: Sendable {
        case files([ReviewFile])
        case conversation(PullConversation)
    }

    private func conversationHeader(_ pull: GitHubPull) -> some View {
        let colors = theme.conversation
        let decisions = access?.reviewDecisions(for: pull) ?? []
        let open = pull.status == .open
        return VStack(alignment: .leading, spacing: zoom(10)) {
            HStack(alignment: .top, spacing: zoom(16)) {
                VStack(alignment: .leading, spacing: zoom(4)) {
                    HStack(spacing: zoom(8)) {
                        HStack(spacing: zoom(4)) {
                            if open { ConversationIcon(name: "CircleDot", size: 12) }
                            else { Image(systemName: pull.status == .merged ? "arrow.triangle.merge" : "circle") }
                            Text(pull.status.rawValue)
                        }
                            .font(.conversation(size: zoom(11), weight: .medium))
                            .foregroundStyle(open ? theme.pull.mint : colors.accentText)
                            .padding(.horizontal, zoom(8)).frame(height: zoom(20.5))
                            .background(open ? theme.conversationAddition : colors.selection, in: Capsule()).fixedSize()
                        Text("#\(pull.number)").font(.conversation(size: zoom(12), design: .monospaced)).fixedSize()
                        Text(verbatim: pull.head.label + " → " + pull.base.label)
                            .font(.conversation(size: zoom(11), design: .monospaced)).lineLimit(1).truncationMode(.middle)
                            .textSelection(.enabled).help(pull.head.label + " → " + pull.base.label)
                    }.foregroundStyle(colors.muted)
                    Text(pull.title).font(.conversation(size: zoom(16), weight: .semibold)).tracking(-zoom(0.4))
                        .frame(minHeight: zoom(24)).lineLimit(3).textSelection(.enabled)
                }
                Spacer(minLength: 0)
                if let access, let initial = decisions.first(where: { $0 == .comment }) {
                    Button("Submit review…") {
                        reviewTarget = ReviewTarget(pull: pull, decisions: decisions,
                                                    isAuthor: access.isAuthor, initial: initial)
                    }
                    .buttonStyle(PullActionStyle(.submitReview, working: sendingReview))
                    .disabled(busy || error != nil)
                    .popover(item: $reviewTarget, arrowEdge: .bottom, content: reviewPopover)
                }
            }
            HStack(spacing: zoom(16)) {
                tabs.layoutPriority(1)
                Spacer(minLength: 0)
                if hasLoadedFiles {
                    ViewThatFits(in: .horizontal) {
                        Text("\(reviewedCount) of \(files.count) reviewed")
                        Text("\(reviewedCount)/\(files.count)")
                        Color.clear.frame(width: 0, height: 0)
                    }
                    .font(.conversation(size: zoom(11.5), design: .monospaced)).foregroundStyle(colors.muted)
                    .lineLimit(1)
                }
            }.padding(.top, zoom(4))
        }
        .padding(.horizontal, zoom(20)).padding(.vertical, zoom(14))
        .foregroundStyle(colors.primary).background(colors.panel)
        .appContextMenu {
            if let url = pull.browserURL {
                AppMenuItem("Open on GitHub", systemImage: "arrow.up.right.square") { openURL(url) }
            }
        }
    }

    private func header(_ pull: GitHubPull) -> some View {
        VStack(alignment: .leading, spacing: zoom(7)) {
            summaryLine(pull)
            Text(pull.title)
                .font(.system(size: zoom(18), weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(3).help(pull.title).textSelection(.enabled)
            HStack(alignment: .bottom, spacing: zoom(12)) {
                tabs
                Spacer(minLength: 0)
                actionsButton.padding(.bottom, zoom(5))
            }
        }
        .padding(.horizontal, zoom(18)).padding(.top, zoom(11))
        .background(theme.pull.rail)
    }

    private func summaryLine(_ pull: GitHubPull) -> some View {
        HStack(spacing: zoom(8)) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: zoom(10)) {
                    metadata(pull).fixedSize()
                    branchRange(pull).fixedSize()
                }
                VStack(alignment: .leading, spacing: zoom(5)) {
                    metadata(pull)
                    branchRange(pull)
                }
            }
            Spacer(minLength: 0)
            if closing {
                Text("Closing…").font(zoom.font(.caption)).actionGlimmer()
                    .accessibilityLabel("Closing pull request")
            } else if loadedSummary != refreshRequest && summaryError == nil {
                ProgressView().controlSize(.small).accessibilityLabel("Refreshing pull request")
            }
        }
    }

    private func metadata(_ pull: GitHubPull) -> some View {
        HStack(spacing: zoom(7)) {
            PullStatus(status: pull.status)
            Text("#\(pull.number)").font(zoom.font(.caption).monospacedDigit()).foregroundStyle(.secondary)
            authorDetails(pull)
        }
    }

    private var tabs: some View {
        HStack(spacing: zoom(16)) {
            detailTab("Conversation", fileTab: false, count: hasLoadedConversation ? conversation.threads.count : nil)
            detailTab("Files changed", fileTab: true, count: hasLoadedFiles ? files.count : nil)
        }
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: showFiles)
    }

    private func authorDetails(_ pull: GitHubPull) -> some View {
        let author = pull.user?.login ?? "Unknown author"
        let activity = pull.updatedAt ?? pull.createdAt
        return HStack(spacing: zoom(5)) {
            Text(AuthorAvatar.displayName(for: author)).font(zoom.font(.caption).weight(.medium)).lineLimit(1)
                .help(author)
            Text(activity.map { "Updated " + $0.formatted(date: .abbreviated, time: .omitted) } ?? "Activity unavailable")
                .font(zoom.font(.caption)).foregroundStyle(.secondary).lineLimit(1)
                .help(activity?.formatted(date: .complete, time: .shortened) ?? "Last activity unavailable")
                .accessibilityIdentifier("pull-request-last-activity")
        }
    }

    private func branchRange(_ pull: GitHubPull) -> some View {
        let baseRepo = pull.base.repo?.fullName ?? repo.id
        let headRepo = pull.head.repo?.fullName
        let crossRepository = headRepo.map { $0.caseInsensitiveCompare(baseRepo) != .orderedSame } ?? false
        let from = crossRepository ? pull.head.displayRef(in: headRepo) : (headRepo == nil ? pull.head.label : pull.head.refName)
        let into = crossRepository ? pull.base.displayRef(in: baseRepo) : pull.base.refName
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: zoom(7)) {
                branchLabel("From", ref: from, fullRef: pull.head.displayRef(in: headRepo)).fixedSize()
                branchLabel("Into", ref: into, fullRef: pull.base.displayRef(in: baseRepo)).fixedSize()
            }
            VStack(alignment: .leading, spacing: zoom(5)) {
                branchLabel("From", ref: from, fullRef: pull.head.displayRef(in: headRepo))
                branchLabel("Into", ref: into, fullRef: pull.base.displayRef(in: baseRepo))
            }
        }
    }

    private func branchLabel(_ title: String, ref: String, fullRef: String) -> some View {
        HStack(spacing: zoom(4)) {
            Text(title).font(zoom.font(.caption).weight(.medium)).foregroundStyle(.secondary).fixedSize()
            Text(ref).font(zoom.font(.caption).monospaced()).truncationMode(.middle).lineLimit(1)
                .foregroundStyle(.primary)
                .help(fullRef)
                .accessibilityLabel(fullRef)
                .accessibilityIdentifier("pull-request-" + title.lowercased())
                .appContextMenu {
                    AppMenuItem("Copy full ref", systemImage: "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(fullRef, forType: .string)
                    }
                }
        }
    }

    private func setActions(_ open: Bool) {
        withAnimation(WorkspaceMotion.selection(reduceMotion: reduceMotion)) { showingActions = open }
    }

    private var actionsButton: some View {
        WorkspaceActionsButton(title: "PR actions", showing: showingActions, working: closing || sendingReview) {
            setActions(!showingActions)
        }
        .accessibilityIdentifier("pull-request-actions")
        .disabled(loadedSummary != refreshRequest && summaryError == nil)
        .popover(item: $reviewTarget, arrowEdge: .bottom, content: reviewPopover)
    }

    private func reviewPopover(_ reviewed: ReviewTarget) -> some View {
        ReviewPopover(api: api, repo: repo, pull: reviewed.pull, decisions: reviewed.decisions,
                      isAuthor: reviewed.isAuthor, posted: showSubmittedReview, sending: $sendingReview,
                      decision: reviewed.initial)
            .appZoomTypography()
    }

    private func actionsDropdown(_ pull: GitHubPull) -> some View {
        let decisions = access?.reviewDecisions(for: pull) ?? []
        return VStack(spacing: zoom(2)) {
            ForEach(decisions, id: \.self) { option in
                ActionsDropdownRow(title: option.title + "…", icon: option.icon) {
                    setActions(false)
                    reviewTarget = ReviewTarget(pull: pull, decisions: decisions,
                                                isAuthor: access?.isAuthor == true, initial: option)
                }
                .disabled(busy || error != nil)
            }
            if !decisions.isEmpty { ActionsDropdownDivider() }
            if let access, !access.methods(for: pull).isEmpty {
                ActionsDropdownRow(title: "Merge pull request…", icon: "arrow.triangle.merge", tint: theme.pull.mint) {
                    setActions(false)
                    mergeTarget = PullMergeTarget(pull: pull, access: access)
                }
                .disabled(busy || error != nil)
            }
            if let url = pull.browserURL {
                ActionsDropdownRow(title: "Open on GitHub", icon: "arrow.up.right.square") {
                    setActions(false)
                    openURL(url)
                }
            }
            if pull.state == "open", access?.canClose == true {
                ActionsDropdownDivider()
                ActionsDropdownRow(title: "Close pull request…", icon: "xmark.circle", tint: theme.patch.deletion) {
                    setActions(false)
                    requestClose()
                }
                .disabled(busy)
            }
        }
        .padding(zoom(6))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pull Request Actions")
        .focusable()
        .focusEffectDisabled()
        .focused($actionsFocused)
        .onAppear { actionsFocused = true }
        .onExitCommand { setActions(false) }
    }

    private func detailTab(_ name: String, fileTab: Bool, count: Int?) -> some View {
        let active = showFiles == fileTab
        return Button {
            if fileTab { revealedReview = nil }
            showFiles = fileTab
        } label: {
            if !showFiles {
                Text(name + (count.map { " (\($0))" } ?? ""))
                    .font(.conversation(size: zoom(12.5), weight: .medium))
                    .foregroundStyle(active ? theme.conversation.primary : theme.conversation.muted)
                    .frame(minHeight: zoom(18.75)).padding(.bottom, zoom(6))
                    .overlay(alignment: .bottom) {
                        if active { theme.conversation.accent.frame(height: zoom(2)) }
                    }
            } else {
                HStack(spacing: zoom(5)) {
                    Text(name).font(.system(size: zoom(12), weight: .medium))
                        .foregroundStyle(active ? Color.primary : .secondary)
                    if let count {
                        Text(count, format: .number).font(zoom.font(.caption).monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, zoom(8))
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if active {
                        Capsule().fill(theme.pull.blue).frame(height: zoom(2))
                    }
                }
            }
        }
        .buttonStyle(PullControlStyle(.plain))
        .accessibilityLabel(name)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func postComment() async {
        guard !sending else { return }
        sending = true; commentError = nil
        defer { sending = false }
        do {
            try await api.comment(message, repo: repo, number: number, replyingTo: replyTo?.inReplyToId ?? replyTo?.id)
            replyTo = nil
            message = ""
            preview = false
            revision += 1
        }
        catch { commentError = error.localizedDescription }
    }

    private struct Refresh: Equatable { let refresh: Int; let revision: Int }
    private struct DetailQuery: Equatable { let refresh: Refresh; let files: Bool }
    private struct ReviewTarget: Identifiable {
        let pull: GitHubPull
        let decisions: [ReviewDecision]
        let isAuthor: Bool
        let initial: ReviewDecision
        var id: Int { pull.number }
    }
}

private struct PullMergeSheet: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    let api: GitHubAPI
    let repo: GitHubRepository
    let target: PullMergeTarget
    let refresh: () -> Void
    let merged: () -> Void
    @State private var selected: PullMergeMethod?
    @State private var merging = false
    @State private var failure: String?

    private var pull: GitHubPull { target.pull }
    private var methods: [PullMergeMethod] { target.access.methods(for: pull) }
    private var blocker: String? { failure ?? target.access.mergeBlocker(for: pull) }

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(14)) {
            WorkspaceModalHeading(title: "Merge pull request #\(pull.number)?", message: pull.title,
                                  icon: "arrow.triangle.merge")
            Grid(alignment: .leading, horizontalSpacing: zoom(12), verticalSpacing: zoom(6)) {
                branch("From", pull.head.displayRef(in: pull.head.repo?.fullName))
                branch("Into", pull.base.displayRef(in: repo.id))
                branch("Commit", String(pull.head.sha.prefix(7)))
            }
            .padding(zoom(10)).frame(maxWidth: .infinity, alignment: .leading).pullCard()
            if let blocker {
                Text(blocker).foregroundStyle(theme.pull.amber)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            } else if let first = methods.first {
                Picker("Merge method", selection: Binding(get: { selected ?? target.preferredMethod ?? first }, set: { selected = $0 })) {
                    ForEach(methods, id: \.self) { method in
                        Text(method.title).tag(method)
                    }
                }
                .pickerStyle(.radioGroup)
                if target.access.mergeState == "UNSTABLE" {
                    Text("Some checks are pending or unsuccessful.").foregroundStyle(theme.pull.amber)
                } else if target.access.mergeState == "BEHIND" {
                    Text("This branch is behind the target branch.").foregroundStyle(theme.pull.amber)
                }
            }
            Divider()
            HStack(spacing: zoom(10)) {
                if let url = pull.browserURL { Link("Open on GitHub", destination: url) }
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(PullActionStyle(.secondary))
                    .keyboardShortcut(.cancelAction)
                if blocker == nil, let first = methods.first {
                    Button(merging ? "Merging…" : "Confirm merge") { submit(selected ?? target.preferredMethod ?? first) }
                        .buttonStyle(PullActionStyle(.primary, working: merging))
                } else {
                    Button("Refresh pull request") { dismiss(); refresh() }
                        .buttonStyle(PullActionStyle(.primary))
                }
            }
        }
        .padding(zoom(20)).frame(width: zoom(440))
        .disabled(merging).interactiveDismissDisabled(merging)
    }

    private func branch(_ label: String, _ ref: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(verbatim: ref).font(zoom.font(.callout).monospaced())
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }

    private func submit(_ method: PullMergeMethod) {
        guard !merging, blocker == nil, methods.contains(method) else { return }
        merging = true
        Task {
            do {
                try await api.mergePull(repo, target: target, method: method)
                dismiss()
                merged()
            } catch {
                failure = error.localizedDescription
                merging = false
            }
        }
    }
}

private struct ReviewPopover: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let api: GitHubAPI
    let repo: GitHubRepository
    let pull: GitHubPull
    let decisions: [ReviewDecision]
    let isAuthor: Bool
    let posted: (PullActivity?) -> Void
    @Binding var sending: Bool
    @State var decision: ReviewDecision
    @State private var message = ""
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(10)) {
            heading
            summaryField
            if isAuthor {
                guidance("You can comment on your own pull request.")
            } else if decisions.count == 1 {
                guidance("You can leave feedback while this pull request is a draft.")
            } else {
                VStack(spacing: zoom(2)) {
                    ForEach(decisions, id: \.self) { option in decisionRow(option) }
                }
            }
            if let error {
                ScrollView {
                    Text(error).font(zoom.font(.caption)).foregroundStyle(theme.pull.amber).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: zoom(70))
            }
            footer
        }
        .padding(zoom(14))
        .frame(width: zoom(320))
        .background(theme.pull.rail.opacity(0.92))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pull-request-review-popover")
        .disabled(sending)
        .interactiveDismissDisabled(sending)
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: decision)
    }

    private var heading: some View {
        HStack(spacing: zoom(8)) {
            Text("Finish your review").font(.system(size: zoom(13), weight: .semibold))
            Spacer(minLength: 0)
            Button("Close review", systemImage: "xmark") { dismiss() }
                .font(zoom.font(.caption2).weight(.semibold))
                .labelStyle(.iconOnly).buttonStyle(PullControlStyle(.toolbar)).foregroundStyle(.secondary)
                .help("Close review")
        }
    }

    private var summaryField: some View {
        let title = decision == .changes ? "What needs to change?" : "Write your review…"
        let hint = decision == .changes ? title : "Leave a review summary comment…"
        let shape = RoundedRectangle(cornerRadius: zoom(10))
        return TextField(title, text: $message, prompt: Text(hint), axis: .vertical)
            .accessibilityLabel(title)
            .accessibilityHint(decision == .approve ? "Summary is optional" : "Summary is required")
            .font(zoom.font(.callout))
            .textFieldStyle(.plain)
            .lineLimit(3...5)
            .padding(zoom(9))
            .background(theme.pull.inset, in: shape)
            .overlay { shape.strokeBorder(theme.pull.stroke).allowsHitTesting(false) }
    }

    private func guidance(_ note: String) -> some View {
        Text(note).font(zoom.font(.caption)).foregroundStyle(.secondary)
    }

    private var footer: some View {
        HStack(spacing: zoom(8)) {
            Text(String(pull.head.sha.prefix(8)))
                .font(zoom.font(.caption2).monospaced()).foregroundStyle(.secondary)
                .help("Reviewed commit: \(pull.head.sha)")
            Spacer(minLength: 0)
            Button("Cancel") { dismiss() }
                .buttonStyle(PullActionStyle(.secondary))
                .keyboardShortcut(.cancelAction)
            Button(sending ? "Submitting…" : "Submit") { Task { await submit() } }
                .buttonStyle(PullActionStyle(.primary, working: sending))
                .accessibilityLabel(sending ? "Submitting review" : submitLabel)
                .disabled(decision != .approve && message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private var submitLabel: String {
        switch decision {
        case .approve: "Approve PR"
        case .changes: "Request changes"
        case .comment: "Submit comment"
        }
    }

    private func decisionRow(_ option: ReviewDecision) -> some View {
        let selected = decision == option
        let explanation = decisionExplanation(option)
        return Button { decision = option } label: {
            HStack(alignment: .top, spacing: zoom(8)) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: zoom(11), weight: .medium))
                    .foregroundStyle(selected ? theme.pull.blue : Color.secondary)
                    .padding(.top, zoom(2))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: zoom(2)) {
                    Text(option.title).font(zoom.font(.callout).weight(.semibold))
                    Text(explanation).font(zoom.font(.caption)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(zoom(7))
            .background(Color.primary.opacity(selected ? 0.08 : 0), in: RoundedRectangle(cornerRadius: zoom(9)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PullControlStyle(.plain))
        .accessibilityLabel(option.title).accessibilityHint(explanation)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func decisionExplanation(_ option: ReviewDecision) -> String {
        switch option {
        case .comment: "Leave general feedback without approval."
        case .approve: "Approve merging these changes."
        case .changes: "Request revisions before merging."
        }
    }

    private func submit() async {
        guard !sending else { return }
        sending = true
        error = nil
        defer { sending = false }
        do {
            let review = try await api.review(decision, body: message, repo: repo, pull: pull)
            posted(review)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
