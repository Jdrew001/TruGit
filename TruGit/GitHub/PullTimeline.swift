import SwiftUI

// The canvas uses grayscale antialiasing. On dark macOS surfaces the
// native text renderer adds stroke weight, particularly at 10–13 points.
extension Font {
    static func conversation(size: CGFloat, weight: Font.Weight = .regular,
                             design: Font.Design = .default) -> Font {
        let opticalWeight: Font.Weight = weight == .semibold ? .medium : weight == .medium ? .regular : .light
        return .system(size: size, weight: opticalWeight, design: design)
    }
}

struct ConversationIcon: View {
    @Environment(\.appZoomLevel) private var zoom
    let name: String
    var size: CGFloat = 14

    var body: some View {
        Image("Conversation" + name).resizable().frame(width: zoom(size), height: zoom(size))
            .accessibilityHidden(true)
    }
}

struct ConversationCard<Content: View>: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: zoom(16), style: .circular)
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(zoom(1))
            .background(theme.conversation.panel)
            .clipShape(shape)
            .overlay { shape.strokeBorder(theme.conversation.divider, lineWidth: zoom(1)).allowsHitTesting(false) }
    }
}

struct ConversationHeader<Content: View>: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    var horizontal: CGFloat = 16
    var vertical: CGFloat = 8
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: zoom(8)) { content }
            .font(.conversation(size: zoom(11.5)))
            .frame(maxWidth: .infinity, minHeight: zoom(17.25), alignment: .leading)
            .padding(.horizontal, zoom(horizontal)).padding(.vertical, zoom(vertical))
            .background(theme.conversation.card)
        theme.conversation.subtle.frame(height: zoom(1))
    }
}

struct PullDescriptionCard: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let pull: GitHubPull
    let cache: PullRenderCache

    var body: some View {
        let colors = theme.conversation
        let author = pull.user?.login ?? "GitHub"
        ConversationCard {
            ConversationHeader(vertical: 10) {
                AuthorAvatar(name: author)
                Text(AuthorAvatar.displayName(for: author)).fontWeight(.medium).lineLimit(1)
                let date = pull.createdAt.map { " · " + $0.formatted(date: .abbreviated, time: .omitted) } ?? ""
                Text("opened this pull request" + date).foregroundStyle(colors.muted)
                Spacer(minLength: 0)
                Text("Description").font(.conversation(size: zoom(10.5), design: .monospaced))
                    .foregroundStyle(colors.muted).padding(.horizontal, zoom(8)).frame(height: zoom(19.75))
                    .background(colors.input, in: RoundedRectangle(cornerRadius: zoom(6)))
                    .fixedSize()
            }
            PullMessage(pull.body ?? "", cache: cache, description: true).padding(zoom(16))
        }
    }
}

struct PullBranchEvent: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let pull: GitHubPull
    let count: Int

    var body: some View {
        let colors = theme.conversation
        HStack(spacing: zoom(10)) {
            ConversationIcon(name: "GitCommit", size: 12)
                .foregroundStyle(colors.accentText)
                .frame(width: zoom(24), height: zoom(24)).background(colors.panel, in: Circle())
                .overlay { Circle().strokeBorder(colors.divider) }
            HStack(spacing: zoom(4)) {
                let author = AuthorAvatar.displayName(for: pull.user?.login ?? "GitHub")
                let files = count == 1 ? "1 file" : "\(count) files"
                Text("\(Text(author).bold().foregroundStyle(colors.primary)) pushed \(Text(files).monospaced()) to")
                Text(verbatim: pull.head.refName).font(.conversation(size: zoom(11), design: .monospaced))
                    .lineLimit(1).truncationMode(.middle).help(pull.head.refName)
                    .padding(.horizontal, zoom(6)).padding(.vertical, zoom(2))
                    .background(colors.card, in: RoundedRectangle(cornerRadius: zoom(4)))
                    .overlay { RoundedRectangle(cornerRadius: zoom(4)).strokeBorder(colors.subtle) }
            }.font(.conversation(size: zoom(11.5))).foregroundStyle(colors.secondary)
        }.padding(.vertical, zoom(2))
    }
}

struct PullActivityCard: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let thread: PullConversation.Thread
    let cache: PullRenderCache
    let author: String?
    let canReply: Bool
    let showFile: (String) -> Void
    let reply: (PullActivity) -> Void
    @State private var expanded = false
    @State private var visibleReplies = 4

    private var entry: PullActivity { thread.entry }
    private var colors: ThemePalette.Workspace { theme.conversation }

    var body: some View {
        let login = entry.user?.login ?? "GitHub"
        HStack(alignment: .top, spacing: 0) {
            AuthorAvatar(name: login, size: 18)
                .frame(width: zoom(24), height: zoom(24)).background(colors.history, in: Circle())
                .overlay { Circle().strokeBorder(colors.divider) }.padding(.top, zoom(12))
            ConversationCard {
                ConversationHeader {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: zoom(8)) {
                            identity(login)
                            if let path = entry.path { fileReference(path).frame(minWidth: zoom(80)) }
                        }
                        VStack(alignment: .leading, spacing: zoom(4)) {
                            identity(login)
                            if let path = entry.path { fileReference(path) }
                        }
                    }
                    Spacer(minLength: 0)
                    if let date = entry.date {
                        Text(date.formatted(date: .abbreviated, time: .omitted) + " · " +
                             date.formatted(date: .omitted, time: .shortened))
                            .font(.conversation(size: zoom(11))).tracking(zoom(0.07)).foregroundStyle(colors.muted)
                    }
                }
                if let path = entry.path, let hunk = entry.diffHunk, !hunk.isEmpty {
                    context(hunk, path: path)
                }
                HStack(alignment: .top, spacing: zoom(12)) {
                    PullMessage(entry.body ?? "", cache: cache).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Reply") { reply(entry) }
                        .buttonStyle(PullControlStyle(.inline)).font(.conversation(size: zoom(11)))
                        .foregroundStyle(colors.muted).frame(height: zoom(16.5)).disabled(!canReply)
                        .accessibilityIdentifier(entry.path == nil ? "quote-\(entry.key)" : "reply-\(entry.key)")
                }.padding(zoom(16))
                ForEach(thread.replies.prefix(visibleReplies), id: \.key) { item in
                    colors.subtle.frame(height: zoom(1))
                    let user = item.user?.login ?? "GitHub"
                    HStack(alignment: .top, spacing: zoom(8)) {
                        AuthorAvatar(name: user, size: 18)
                        VStack(alignment: .leading, spacing: zoom(6)) {
                            Text(AuthorAvatar.displayName(for: user)).font(.conversation(size: zoom(11.5), weight: .semibold))
                            PullMessage(item.body ?? "", cache: cache)
                        }
                    }.padding(zoom(12))
                }
                if thread.replies.count > visibleReplies {
                    let remaining = thread.replies.count - visibleReplies
                    Button("Show \(min(12, remaining)) more replies") { visibleReplies += 12 }
                        .buttonStyle(.link).tint(colors.accentText)
                        .font(.conversation(size: zoom(11.5))).padding(zoom(12))
                }
            }
        }
    }

    private func identity(_ login: String) -> some View {
        HStack(spacing: zoom(8)) {
            Text(AuthorAvatar.displayName(for: login)).fontWeight(.medium).lineLimit(1).help(login)
            if let role = role(login) {
                Text(role).font(.conversation(size: zoom(10), weight: .medium)).foregroundStyle(colors.muted)
                    .padding(.horizontal, zoom(6)).frame(minHeight: zoom(15))
                    .background(colors.input, in: RoundedRectangle(cornerRadius: zoom(4)))
            }
            if entry.state != nil {
                Text(entry.title).foregroundStyle(entry.state == "APPROVED" ? theme.pull.mint :
                    entry.state == "CHANGES_REQUESTED" ? theme.pull.amber : colors.secondary)
            }
        }
    }

    private func role(_ login: String) -> String? {
        if author?.caseInsensitiveCompare(login) == .orderedSame { return "Author" }
        switch AvatarPerson.agent(for: login) {
        case .actions: return "CI Bot"
        case .copilot, .codex, .devin: return "AI Reviewer"
        default: break
        }
        guard let role = entry.authorAssociation, role != "NONE" else { return nil }
        return role.replacingOccurrences(of: "_", with: " ").capitalized
    }

    private func fileReference(_ path: String) -> some View {
        let label = path + (entry.line.map { ":\($0)" } ?? entry.originalLine.map { ":\($0) · outdated" } ?? "")
        return Button { showFile(path) } label: {
            Text(verbatim: label).lineLimit(1).truncationMode(.middle)
                .font(.conversation(size: zoom(10.5), design: .monospaced))
                .foregroundStyle(colors.accentText).padding(.horizontal, zoom(8)).frame(height: zoom(19.75))
                .background(colors.selection, in: RoundedRectangle(cornerRadius: zoom(6)))
        }.buttonStyle(PullControlStyle(.inline)).help(label)
    }

    @State private var snippet: Snippet?

    private struct Snippet: Sendable {
        let line: AttributedString
        let removed: Bool
    }

    private struct SnippetRequest: Equatable {
        let hunk: String
        let theme: AppTheme

        nonisolated func highlight() async -> Snippet {
            let last = hunk.split(whereSeparator: \.isNewline).last ?? ""
            let text = " +-".contains(last.first ?? " ") ? last.dropFirst() : last
            // The complete hunk remains available via the paged code disclosure.
            let line = String(text.prefix(2_000)) + (text.count > 2_000 ? "…" : "")
            return Snippet(line: CodeHighlighting.conversationLine(line, theme: theme), removed: last.first == "-")
        }
    }

    private func context(_ hunk: String, path: String) -> some View {
        let request = SnippetRequest(hunk: hunk, theme: theme)
        return VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                Button { expanded.toggle() } label: {
                    Text(snippet?.line ?? AttributedString(" "))
                        .font(.conversation(size: zoom(11.5), design: .monospaced))
                        .fixedSize().padding(.horizontal, zoom(16)).frame(height: zoom(33.25))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Code context")
                .accessibilityValue(expanded ? "Expanded" : "Collapsed")
                .help(expanded ? "Collapse code context" : "Show code context")
            }
            .background(snippet?.removed == true ? theme.patch.removed : theme.conversationAddition)
            .task(id: request) {
                let result = await request.highlight()
                if !Task.isCancelled { snippet = result }
            }
            colors.subtle.frame(height: zoom(1))
            if expanded { PatchText(text: hunk, path: path, compact: true) }
        }
    }
}

struct PullCommentComposer: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.appZoomLevel) private var zoom
    let login: String
    let author: String
    @Binding var message: String
    @Binding var replyingTo: PullActivity?
    @Binding var preview: Bool
    let focus: FocusState<Bool>.Binding
    let sending: Bool
    let error: String?
    let close: (() -> Void)?
    let closing: Bool
    let submit: () -> Void

    private var colors: ThemePalette.Workspace { theme.conversation }
    private var trimmed: String { message.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ConversationCard {
            ConversationHeader(horizontal: 14) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: zoom(8)) { tabs; Spacer(minLength: 0); tools }
                    VStack(alignment: .leading, spacing: zoom(8)) { tabs; tools }
                }
            }
            VStack(alignment: .leading, spacing: zoom(12)) {
                if let error { Text(error).font(zoom.font(.caption)).foregroundStyle(theme.pull.amber).textSelection(.enabled) }
                if let replyingTo {
                    HStack {
                        Text("Reply to " + (replyingTo.user?.login ?? "thread") + " · " + (replyingTo.path ?? ""))
                        Spacer()
                        Button("Cancel reply") { self.replyingTo = nil }.buttonStyle(.link).tint(colors.accentText)
                    }.font(zoom.font(.caption))
                }
                editor
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: zoom(8)) { closeButton; Spacer(minLength: 0); submitButton }
                    VStack(alignment: .trailing, spacing: zoom(8)) { closeButton; submitButton }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }.padding(zoom(14))
        }.buttonStyle(PullControlStyle(.plain)).disabled(sending)
    }

    @ViewBuilder private var closeButton: some View {
        if let close {
            Button("Close pull request", action: close)
                .buttonStyle(PullActionStyle(.close))
                .disabled(closing)
        }
    }

    private var submitButton: some View {
        Button(sending ? "Posting…" : replyingTo == nil ? "Comment" : "Send reply", action: submit)
            .buttonStyle(PullActionStyle(.comment, working: sending))
            .disabled(trimmed.isEmpty)
    }

    private var tabs: some View {
        HStack(spacing: zoom(8)) {
            AuthorAvatar(name: login)
            HStack(spacing: 0) {
                ForEach([false, true], id: \.self) { tab in
                    Button { preview = tab } label: {
                        Text(tab ? "Preview" : "Write").frame(width: zoom(62), height: zoom(20.5))
                            .foregroundStyle(tab == preview ? colors.primary : colors.muted)
                            .background(tab == preview ? colors.segmentActive : Color.clear,
                                        in: RoundedRectangle(cornerRadius: zoom(4)))
                    }.accessibilityAddTraits(tab == preview ? .isSelected : [])
                }
            }
            .font(.conversation(size: zoom(11), weight: .medium))
            .padding(zoom(3)).background(colors.input, in: RoundedRectangle(cornerRadius: zoom(6)))
            .overlay { RoundedRectangle(cornerRadius: zoom(6)).strokeBorder(colors.divider) }
        }
    }

    private var tools: some View {
        HStack(spacing: zoom(4)) {
            tool("Code", "`code`")
            tool("Quote", "> ")
            tool("Task", "- [ ] ")
        }
    }

    private func tool(_ name: String, _ snippet: String) -> some View {
        Button {
            preview = false
            message += (message.isEmpty ? "" : " ") + snippet
            focus.wrappedValue = true
        } label: {
            Text(name).font(.conversation(size: zoom(10.5), design: .monospaced)).foregroundStyle(colors.secondary)
                .padding(.horizontal, zoom(8)).frame(height: zoom(19.75))
                .background(colors.input, in: RoundedRectangle(cornerRadius: zoom(4)))
        }
    }

    private var editor: some View {
        let shape = RoundedRectangle(cornerRadius: zoom(12))
        return Group {
            if preview {
                Text(verbatim: trimmed.isEmpty ? "Nothing to preview yet." : trimmed)
                    .foregroundStyle(trimmed.isEmpty ? colors.muted : colors.primary).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                let title = replyingTo == nil ? "Write a comment…" : "Write a reply…"
                let prompt = "Leave a review comment, mention @\(author), or paste code…"
                TextField(title, text: $message, prompt: Text(prompt).foregroundColor(colors.muted), axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(3, reservesSpace: true).focused(focus)
                    .accessibilityLabel(title)
            }
        }
        .font(.conversation(size: zoom(12.5))).lineSpacing(zoom(5.3))
        .padding(.horizontal, zoom(15)).padding(.vertical, zoom(11))
        .frame(maxWidth: .infinity, minHeight: zoom(82), alignment: .topLeading)
        .background(colors.input, in: shape).overlay { shape.strokeBorder(colors.divider).allowsHitTesting(false) }
    }
}
