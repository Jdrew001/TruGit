import SwiftUI

struct PullDetailView: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabSelection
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
    @State private var hasLoadedConversation = false
    @State private var submittedReviews: [String: PullActivity] = [:]
    @State private var revealedReview: String?
    @State private var files: [ReviewFile] = []
    @State private var hasLoadedFiles = false
    @State private var selectedFile: String?
    @State private var showFiles = true
    @State private var message = ""
    @State private var reviewTarget: ReviewTarget?
    @State private var sendingReview = false
    @State private var replyTo: PullActivity?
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
            if let pull {
                header(pull)
                Divider()
            }
            if let error = summaryError ?? error {
                HStack {
                    Text(error).font(zoom.font(.callout)).foregroundStyle(theme.pull.amber).textSelection(.enabled)
                    Spacer()
                    Button("Reload") { revision += 1 }
                }.padding(zoom(8))
            }
            if loadedSummary != summary && pull == nil && summaryError == nil {
                ProgressView("Loading pull request…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if pull != nil { detailPanes }
        }
        .frame(minWidth: zoom(230), maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(showingActions)
        .overlayPreferenceValue(WorkspaceDropdownAnchors.self) { anchors in
            WorkspaceDropdownHost(active: showingActions ? .actions : nil, anchors: anchors,
                                  dismiss: { setActions(false) }) { _ in
                if let pull { actionsDropdown(pull) }
            }
        }
        // The repository toolbar has its own Actions anchor above this view.
        .transformPreference(WorkspaceDropdownAnchors.self) { $0.removeAll() }
        .workspaceSheet(item: $mergeTarget) { target in
            PullMergeSheet(api: api, repo: repo, target: target,
                           refresh: { revision += 1 }, merged: { didMerge(target.pull) })
                .appZoomTypography()
        }
        .task(id: summary) { await loadSummary(summary) }
        .task(id: panel) { await load(panel) }
    }

    private var detailPanes: some View {
        ZStack {
            filesPanel
                .opacity(showFiles ? 1 : 0)
                .accessibilityHidden(!showFiles)
                .disabled(!showFiles)
                .allowsHitTesting(showFiles)
            // Delay description layout until Conversation opens. Once loaded, keep
            // its scroll position and expanded replies when returning to Files.
            if !showFiles || hasLoadedConversation {
                VStack(spacing: 0) {
                    conversationPanel
                    Divider()
                    commentComposer
                }
                .opacity(showFiles ? 0 : 1)
                .accessibilityHidden(showFiles)
                .disabled(showFiles)
                .allowsHitTesting(!showFiles)
            }
        }
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: showFiles)
    }

    @ViewBuilder
    private var filesPanel: some View {
        if !files.isEmpty {
            PersonalFileReview(files: files, selection: $selectedFile, login: login, repository: repo.id, number: number)
        } else if showFiles && loading {
            ProgressView("Loading changed files…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if showFiles && error == nil {
            ContentUnavailableView("No changed files", systemImage: "doc")
        }
    }

    private var commentComposer: some View {
        HStack(alignment: .bottom, spacing: zoom(10)) {
            AuthorAvatar(name: login)
            VStack(alignment: .leading, spacing: zoom(5)) {
                if let commentError {
                    Text(commentError).font(zoom.font(.caption)).foregroundStyle(theme.pull.amber).textSelection(.enabled)
                }
                if let replyTo {
                    HStack {
                        Text("Reply to " + (replyTo.user?.login ?? "thread") + " · " + (replyTo.path ?? "")).font(zoom.font(.caption))
                        Spacer()
                        Button("Cancel reply") { self.replyTo = nil }.buttonStyle(.link)
                    }
                }
                TextField(replyTo == nil ? "Write a comment…" : "Write a reply…", text: $message, axis: .vertical)
                    .lineLimit(1...5).textFieldStyle(.plain).padding(zoom(9))
                    .background(theme.pull.inset, in: RoundedRectangle(cornerRadius: zoom(6)))
                    .overlay { RoundedRectangle(cornerRadius: zoom(6)).strokeBorder(theme.pull.stroke).allowsHitTesting(false) }
            }
            Button(sending ? "Posting…" : replyTo == nil ? "Comment" : "Send reply") { Task { await postComment() } }
                .buttonStyle(PullPrimaryButton(working: sending))
                .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(zoom(12))
        .frame(maxWidth: zoom(680))
        .frame(maxWidth: .infinity)
        .background(theme.pull.rail).disabled(sending)
    }

    private var conversationPanel: some View {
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
                    LazyVStack(alignment: .leading, spacing: zoom(12)) {
                        if page == 0, let pull, let body = pull.body, !body.isEmpty {
                            descriptionCard(body, pull: pull)
                        }
                        ForEach(conversation.threads[start..<end]) { thread in
                            PullActivityCard(entry: thread.entry, replies: thread.replies, canReply: !sending) { replyTo = $0 }
                                .id(thread.id)
                        }
                        if pull != nil && count == 0 {
                            if loading {
                                ProgressView("Loading conversation…").controlSize(.small)
                            } else if error == nil {
                                Text("No comments or reviews yet").foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(zoom(18))
                    .frame(maxWidth: zoom(680), alignment: .leading)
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

    private func descriptionCard(_ body: String, pull: GitHubPull) -> some View {
        let author = pull.user?.login ?? "GitHub"
        return VStack(alignment: .leading, spacing: zoom(9)) {
            HStack(spacing: zoom(7)) {
                AuthorAvatar(name: author, size: 20)
                Text(AuthorAvatar.displayName(for: author)).font(zoom.font(.callout).weight(.semibold))
                Text("Description").font(zoom.font(.caption)).foregroundStyle(.secondary)
                Spacer(minLength: zoom(4))
                if let opened = pull.createdAt {
                    Text(opened.formatted(date: .abbreviated, time: .omitted))
                        .font(zoom.font(.caption)).foregroundStyle(.secondary)
                }
            }
            PullMessage(body)
        }
        .padding(zoom(14)).frame(maxWidth: .infinity, alignment: .leading).pullCard()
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
        .labelStyle(.iconOnly).buttonStyle(.borderless).controlSize(.small)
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
        loading = true
        error = nil
        do {
            let panel = try await loadPanel(files: request.files)
            guard request == panelRequest, !Task.isCancelled else { return }
            switch panel {
            case .files(let files):
                self.files = files
                hasLoadedFiles = true
            case .conversation(let conversation):
                hasLoadedConversation = true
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
        HStack(spacing: zoom(14)) {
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
                .contextMenu {
                    Button("Copy full ref") {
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
        .popover(item: $reviewTarget, arrowEdge: .bottom) { reviewed in
            ReviewPopover(api: api, repo: repo, pull: reviewed.pull, decisions: reviewed.decisions,
                          isAuthor: reviewed.isAuthor, posted: showSubmittedReview, sending: $sendingReview,
                          decision: reviewed.initial)
                .appZoomTypography()
        }
    }

    private func actionsDropdown(_ pull: GitHubPull) -> some View {
        let access = loadedSummary == refreshRequest ? permissions : nil
        let decisions = access?.reviewDecisions(for: pull) ?? []
        let busy = closing || sending || sendingReview || loading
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
                        .matchedGeometryEffect(id: "selectedPullRequestTab", in: tabSelection)
                }
            }
        }
        .buttonStyle(.plain)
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
                Picker("Merge method", selection: Binding(get: { selected ?? first }, set: { selected = $0 })) {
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
                Button(zoomed: "Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                if blocker == nil, let first = methods.first {
                    Button(merging ? "Merging…" : "Confirm merge") { submit(selected ?? first) }
                        .buttonStyle(PullPrimaryButton(tint: theme.pull.mint, working: merging))
                } else {
                    Button(zoomed: "Refresh pull request") { dismiss(); refresh() }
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

private struct PullActivityCard: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let entry: PullActivity
    let replies: [PullActivity]
    let canReply: Bool
    let reply: (PullActivity) -> Void
    @State private var expanded = false
    @State private var visibleReplies = 4

    private var accent: Color {
        switch entry.state {
        case "APPROVED": theme.pull.mint
        case "CHANGES_REQUESTED": theme.pull.amber
        default: entry.path == nil ? .secondary : theme.pull.blue
        }
    }

    var body: some View {
        let author = entry.user?.login ?? "GitHub"
        VStack(alignment: .leading, spacing: zoom(9)) {
            HStack(spacing: zoom(7)) {
                AuthorAvatar(name: author, size: 20)
                Text(AuthorAvatar.displayName(for: author)).font(zoom.font(.callout).weight(.semibold))
                Text(entry.title).foregroundStyle(accent).font(zoom.font(.caption))
                Spacer(minLength: zoom(4))
                if let date = entry.date {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                        .font(zoom.font(.caption2)).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: zoom(9)) {
                if let path = entry.path {
                    Label(path + (entry.line.map { ":\($0)" } ?? entry.originalLine.map { ":\($0) · outdated" } ?? ""),
                          systemImage: "chevron.left.forwardslash.chevron.right")
                        .font(zoom.font(.caption).monospaced()).foregroundStyle(theme.pull.blue).textSelection(.enabled)
                    if let hunk = entry.diffHunk, !hunk.isEmpty {
                        Button {
                            expanded.toggle()
                        } label: {
                            HStack(spacing: zoom(4)) {
                                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                                    .frame(width: zoom(10))
                                Text("Code context")
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .font(zoom.font(.caption))
                        .accessibilityLabel("Code context")
                        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
                        if expanded { PatchText(text: hunk, path: path, compact: true) }
                    }
                }
                if let body = entry.body, !body.isEmpty { PullMessage(body) }
                ForEach(replies.prefix(visibleReplies), id: \.key) { item in
                    Divider()
                    HStack(alignment: .top) {
                        AuthorAvatar(name: item.user?.login ?? "GitHub", size: 20)
                        VStack(alignment: .leading, spacing: zoom(4)) {
                            Text(AuthorAvatar.displayName(for: item.user?.login ?? "GitHub")).font(zoom.font(.caption).bold())
                            PullMessage(item.body ?? "")
                        }
                    }
                }
                if replies.count > visibleReplies {
                    let remaining = replies.count - visibleReplies
                    Button("Show \(min(12, remaining)) more replies") { visibleReplies += 12 }
                        .buttonStyle(.link).font(zoom.font(.caption))
                }
                if entry.path != nil { Button("Reply") { reply(entry) }.buttonStyle(.link).font(zoom.font(.caption)).disabled(!canReply) }
            }
        }
        .padding(zoom(13)).frame(maxWidth: .infinity, alignment: .leading).pullCard()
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
                .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.secondary)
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
                .controlSize(.small)
                .keyboardShortcut(.cancelAction)
            Button(sending ? "Submitting…" : "Submit") { Task { await submit() } }
                .buttonStyle(PullPrimaryButton(working: sending))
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
        .buttonStyle(.plain)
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
