import SwiftUI

struct PullInspector: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.appZoomLevel) private var zoom
    let api: GitHubAPI
    let repo: GitHubRepository
    let pull: GitHubPull
    let access: PullActionPermissions?
    let decisions: [String: PersonalPullReview.Outcome]
    let refreshID: Int
    let conversationVisible: Bool
    let busy: Bool
    let refresh: () -> Void
    let merge: (PullMergeTarget) -> Void

    @State private var checks: [GitHubAPI.Check]?
    @State private var checksUnavailable = false
    @State private var expanded = true
    @State private var selectedCheck: String?
    @State private var method: PullMergeMethod?
    @State private var requesting = false
    @State private var sending = false
    @State private var reviewer = ""
    @State private var error: String?
    private var colors: ThemePalette.Workspace { theme.conversation }
    private var methods: [PullMergeMethod] { access?.methods(for: pull) ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(20)) {
            checksSection
            reviewersSection
            labels
            readiness
        }
        .padding(zoom(16)).frame(maxWidth: .infinity, alignment: .leading)
        .buttonStyle(.plain).background(colors.panel)
        .task(id: conversationVisible ? CheckRequest(sha: pull.head.sha, refresh: refreshID) : nil) {
            guard conversationVisible else { return }
            await monitorChecks()
        }
    }

    private func monitorChecks() async {
        checks = nil
        checksUnavailable = false
        while !Task.isCancelled {
            var delay: TimeInterval = 15
            do {
                let loaded = try await api.checks(repo, sha: pull.head.sha)
                guard !Task.isCancelled else { return }
                checks = loaded
                checksUnavailable = false
                guard loaded.contains(where: \.pending) else { return }
            } catch {
                guard !Task.isCancelled else { return }
                checksUnavailable = true
                // Keep the last result during a temporary outage.
                guard checks != nil else { return }
                if let failure = error as? GitHubFailure {
                    if let retryAt = failure.retryAt {
                        delay = max(delay, retryAt.timeIntervalSinceNow)
                    } else if let code = failure.statusCode, code < 500 {
                        return
                    }
                }
            }
            do { try await Task.sleep(for: .seconds(delay)) }
            catch { return }
        }
    }

    private struct CheckRequest: Equatable {
        let sha: String
        let refresh: Int
    }

    private func heading(_ title: String) -> some View {
        Text(title.uppercased()).tracking(zoom(0.63)).font(.conversation(size: zoom(10.5), weight: .semibold))
            .foregroundStyle(colors.muted).frame(minHeight: zoom(16))
    }

    private func group<Content: View>(_ radius: CGFloat = 12, @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: zoom(radius), style: .circular)
        return VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(zoom(1)).background(colors.card).clipShape(shape)
            .overlay { shape.strokeBorder(colors.divider).allowsHitTesting(false) }
    }

    private var checksSection: some View {
        let items = checks ?? []
        let passed = items.filter(\.passed).count
        let failed = items.contains(where: \.failed)
        let passing = !items.isEmpty && passed == items.count
        let status = passing ? "Passing" : failed ? "Failing" : "Pending"
        return VStack(spacing: zoom(8)) {
            Button { expanded.toggle() } label: {
                HStack(spacing: zoom(4)) {
                    heading(items.isEmpty ? "GitHub Checks" : "GitHub Checks · \(passed)/\(items.count)")
                    Spacer(minLength: 0)
                    if !items.isEmpty {
                        checkIcon(passing, failed)
                        Text(status).font(.conversation(size: zoom(11), weight: .medium))
                        ConversationIcon(name: "ChevronDown", size: 12).rotationEffect(.degrees(expanded ? 180 : 0))
                    }
                }.foregroundStyle(tint(passing, failed))
            }.disabled(items.isEmpty)
            group {
                if expanded && !items.isEmpty {
                    ForEach(items, id: \.key) { check in
                        if check.key != items.first?.key { colors.subtle.frame(height: zoom(1)) }
                        checkRow(check)
                    }
                } else {
                    let summary = items.isEmpty ? (checksUnavailable ? "Checks unavailable" :
                        checks == nil ? "Loading checks…" : "No checks reported") : "\(passed) of \(items.count) checks passed"
                    Text(summary).font(.conversation(size: zoom(11.5))).foregroundStyle(colors.secondary)
                        .padding(.vertical, zoom(10)).padding(.horizontal, zoom(12))
                }
            }
            if checksUnavailable && !items.isEmpty {
                Text("Couldn’t refresh checks. Showing last results.")
                    .font(.conversation(size: zoom(11))).foregroundStyle(colors.muted)
            }
        }
    }

    private func tint(_ passed: Bool, _ failed: Bool) -> Color {
        passed ? theme.pull.mint : failed ? theme.patch.deletion : theme.pull.amber
    }

    private func checkIcon(_ passed: Bool, _ failed: Bool) -> some View {
        Group {
            if passed { ConversationIcon(name: "CheckCircle2") }
            else { Image(systemName: failed ? "xmark.circle" : "clock").font(.conversation(size: zoom(13))) }
        }.foregroundStyle(tint(passed, failed))
            .frame(width: zoom(14), height: zoom(14))
    }

    @ViewBuilder
    private func checkRow(_ check: GitHubAPI.Check) -> some View {
        Button { selectedCheck = selectedCheck == check.key ? nil : check.key } label: {
            HStack(spacing: zoom(8)) {
                checkIcon(check.passed, check.failed)
                VStack(alignment: .leading, spacing: 0) {
                    Text(check.name ?? check.context ?? "Check").font(.conversation(size: zoom(11.5), weight: .medium))
                        .frame(height: zoom(17.25))
                    Text(check.app?.name ?? check.description ?? check.result)
                        .font(.conversation(size: zoom(10), design: .monospaced)).foregroundStyle(colors.muted)
                        .frame(height: zoom(15))
                }.lineLimit(1)
                Spacer(minLength: 0)
                if let duration = check.duration {
                    Text(duration).font(.conversation(size: zoom(10.5), design: .monospaced)).foregroundStyle(colors.muted).fixedSize()
                }
            }.padding(.horizontal, zoom(12)).padding(.vertical, zoom(8)).contentShape(Rectangle())
        }
        .accessibilityValue(check.result)
        if selectedCheck == check.key {
            VStack(alignment: .leading, spacing: zoom(6)) {
                Text(check.output?.title ?? check.description ?? check.result.capitalized)
                    .font(.conversation(size: zoom(11))).foregroundStyle(colors.secondary)
                if let summary = check.output?.summary, !summary.isEmpty {
                    Text(verbatim: summary).font(.conversation(size: zoom(10), design: .monospaced))
                        .foregroundStyle(tint(check.passed, check.failed)).padding(zoom(8))
                        .background(colors.input, in: RoundedRectangle(cornerRadius: zoom(8)))
                }
            }.textSelection(.enabled).padding(zoom(12)).frame(maxWidth: .infinity, alignment: .leading).background(colors.history)
        }
    }

    private struct Reviewer: Identifiable {
        let id: String
        let role: String
        let status: String
    }

    private var reviewers: [Reviewer] {
        var users: [String: Reviewer] = [:]
        for (login, decision) in decisions where login != pull.user?.login {
            let agent = AvatarPerson.agent(for: login)
            let role = agent == .copilot || agent == .codex ? "AI Reviewer" : "Reviewer"
            users[login] = Reviewer(id: login, role: role, status: decision.title)
        }
        for user in pull.requestedReviewers ?? [] {
            users[user.login] = Reviewer(id: user.login, role: "Reviewer", status: "Pending")
        }
        return users.values.sorted { $0.id < $1.id } + (pull.requestedTeams ?? []).map {
            Reviewer(id: "@" + $0.name, role: "Team", status: "Pending")
        }
    }

    private var reviewersSection: some View {
        let items = reviewers
        return VStack(alignment: .leading, spacing: zoom(8)) {
            HStack {
                heading("Reviewers")
                Spacer()
                if pull.state == "open", let role = access?.role, role != .read {
                    Button { requesting.toggle() } label: {
                        HStack(spacing: zoom(4)) { ConversationIcon(name: "UserPlus", size: 12); Text("Request") }
                            .font(.conversation(size: zoom(11), weight: .medium)).foregroundStyle(colors.accentText)
                    }
                    .buttonStyle(PullControlStyle(.inline))
                    .disabled(sending || busy)
                }
            }
            if requesting {
                group {
                    HStack {
                        TextField("GitHub username", text: $reviewer).textFieldStyle(.plain)
                        Button("Request review") { Task { await sendRequest() } }
                            .buttonStyle(PullActionStyle(.primary, working: sending))
                            .disabled(sending || busy || reviewer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }.padding(zoom(10)).font(.conversation(size: zoom(11.5))).disabled(sending)
                    if let error { Text(error).font(zoom.font(.caption)).foregroundStyle(theme.pull.amber).padding(zoom(8)) }
                }
            }
            group {
                if items.isEmpty {
                    Text("No reviewers").font(.conversation(size: zoom(11.5))).foregroundStyle(colors.secondary).padding(zoom(12))
                }
                ForEach(items) { item in
                    if item.id != items.first?.id { colors.subtle.frame(height: zoom(1)) }
                    HStack(spacing: zoom(8)) {
                        AuthorAvatar(name: item.id)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(AuthorAvatar.displayName(for: item.id)).font(.conversation(size: zoom(12), weight: .medium))
                                .frame(height: zoom(18))
                            Text(item.role).font(.conversation(size: zoom(10))).foregroundStyle(colors.muted).frame(height: zoom(15))
                        }.lineLimit(1)
                        Spacer(minLength: 0)
                        let approved = item.status == "Approved"
                        let pending = ["Pending", "Changes requested"].contains(item.status)
                        Text(item.status).font(.conversation(size: zoom(10), weight: .medium))
                            .foregroundStyle(approved ? theme.pull.mint : pending ? theme.pull.amber : colors.secondary)
                            .padding(.horizontal, zoom(8)).frame(height: zoom(19))
                            .background(approved ? theme.conversationAddition : pending ? theme.patch.warning : colors.input,
                                        in: Capsule()).fixedSize()
                    }.padding(.horizontal, zoom(12)).padding(.vertical, zoom(8))
                }
            }
        }
    }

    private func sendRequest() async {
        guard !sending else { return }
        sending = true
        defer { sending = false }
        do {
            try await api.requestReviewer(reviewer.trimmingCharacters(in: .whitespacesAndNewlines), repo: repo, number: pull.number)
            reviewer = ""
            error = nil
            requesting = false
            refresh()
        } catch { self.error = error.localizedDescription }
    }

    @ViewBuilder
    private var labels: some View {
        let items = pull.labels ?? []
        if !items.isEmpty || pull.milestone != nil {
            VStack(alignment: .leading, spacing: zoom(10)) {
                heading("Labels & Milestone")
                if !items.isEmpty {
                    LabelRows(gap: zoom(6)) {
                        ForEach(items, id: \.name) { item in
                            let warning = item.name.hasPrefix("needs-")
                            let accent = ["feature", "enhancement"].contains(item.name)
                            Text(item.name).font(.conversation(size: zoom(11), weight: .medium)).lineLimit(1)
                                .foregroundStyle(warning ? theme.pull.amber : accent ? colors.accentText : colors.secondary)
                                .padding(.horizontal, zoom(10)).frame(height: zoom(20.5))
                                .background(warning ? theme.patch.warning : accent ? colors.selection : colors.card, in: Capsule())
                        }
                    }
                }
                if let milestone = pull.milestone {
                    HStack(spacing: zoom(6)) {
                        ConversationIcon(name: "Tag").foregroundStyle(colors.muted)
                        Text(milestone.title).font(.conversation(size: zoom(11.5))).foregroundStyle(colors.secondary)
                    }
                }
            }
        }
    }

    private var readiness: some View {
        let merged = pull.status == .merged
        let ready = pull.status == .open && access?.mergeState == "CLEAN" && pull.mergeable == true
            && checks?.contains(where: { !$0.passed }) != true
        let passed = checks?.isEmpty == false && checks?.allSatisfy(\.passed) == true
        let title = merged ? "Pull request merged" : ready ? "Ready to merge" :
            pull.status == .closed ? "Pull request closed" : "Merge readiness"
        return group(16) {
            VStack(alignment: .leading, spacing: zoom(12)) {
                HStack(alignment: .top, spacing: zoom(10)) {
                    checkIcon(ready || merged, pull.mergeable == false).padding(.top, zoom(2))
                    VStack(alignment: .leading, spacing: zoom(2)) {
                        Text(title).font(.conversation(size: zoom(12.5), weight: .semibold)).frame(minHeight: zoom(18.75))
                        if pull.state == "open" || merged {
                            Text(merged ? "Merged into \(pull.base.label)" : ready ?
                                 "No conflicts with base branch" + (passed ? " · All checks green" : "") :
                                 access?.mergeBlocker(for: pull) ?? "Check merge status on GitHub.")
                                .font(.conversation(size: zoom(11))).foregroundStyle(colors.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if let access, let first = methods.first {
                    let selected = method.flatMap { methods.contains($0) ? $0 : nil } ?? (methods.contains(.squash) ? .squash : first)
                    HStack(spacing: 0) {
                        Button {
                            merge(PullMergeTarget(pull: pull, access: access, preferredMethod: selected))
                        } label: {
                            Text(selected.title).frame(maxWidth: .infinity, minHeight: zoom(34)).contentShape(Rectangle())
                        }
                        .buttonStyle(PullControlStyle(.plain))
                        theme.pullActionLabel.opacity(0.2).frame(width: zoom(1), height: zoom(34))
                        AppMenu {
                            for choice in methods {
                                AppMenuItem(choice.title, isSelected: choice == selected) { method = choice }
                            }
                        } label: {
                            ConversationIcon(name: "ChevronDown").frame(width: zoom(34), height: zoom(34))
                        }
                        .fixedSize().accessibilityLabel("Merge method").accessibilityValue(selected.title)
                    }
                    .font(.conversation(size: zoom(12), weight: .medium)).foregroundStyle(theme.pullActionLabel)
                    .background(colors.accent, in: RoundedRectangle(cornerRadius: zoom(12)))
                    .opacity(busy ? 0.65 : 1)
                    .disabled(busy)
                }
            }.padding(zoom(14))
        }
    }
}

private struct LabelRows: Layout {
    let gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(proposal.width ?? .infinity, subviews: subviews, origin: nil)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = layout(bounds.width, subviews: subviews, origin: bounds.origin)
    }

    private func layout(_ width: CGFloat, subviews: Subviews, origin: CGPoint?) -> CGSize {
        var x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0, used: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            if x > 0 && x + size.width > width {
                x = 0
                y += height + gap
                height = 0
            }
            if let origin { view.place(at: CGPoint(x: origin.x + x, y: origin.y + y), proposal: ProposedViewSize(size)) }
            used = max(used, x + size.width)
            x += size.width + gap
            height = max(height, size.height)
        }
        return CGSize(width: used, height: y + height)
    }
}
