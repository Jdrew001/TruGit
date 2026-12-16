import SwiftUI

private struct RenderRequest: Hashable, Sendable {
    let source: String
    let theme: AppTheme
    let preview: Bool
}

private struct RenderedMessage: Sendable {
    let request: RenderRequest
    let pages: [[MarkdownBlock]]
    let truncated: Bool
    let hasSummary: Bool
}

// One short-lived cache per PR. No repository content goes to disk.
// Actor isolation also keeps Markdown parsing and highlighting off the UI thread.
actor PullRenderCache {
    private var messages: [RenderRequest: RenderedMessage] = [:]
    private var order: [RenderRequest] = []
    private var cost = 0

    fileprivate func message(_ request: RenderRequest) -> RenderedMessage? {
        guard !Task.isCancelled else { return nil }
        if let hit = messages[request] { return hit }
        let result = MarkdownBlock.render(request)
        guard !Task.isCancelled else { return nil }
        let size = request.source.utf8.count
        guard size <= 256_000 else { return result }
        while order.count >= 64 || cost + size > 512_000 {
            let oldest = order.removeFirst()
            messages[oldest] = nil
            cost -= oldest.source.utf8.count
        }
        messages[request] = result
        cost += size
        order.append(request)
        return result
    }
}

struct PullMessage: View {
    private let source: String

    private let description: Bool
    private let cache: PullRenderCache
    @Environment(\.hangMonitor) private var hangMonitor
    @State private var expanded = false
    @State private var overflows = false
    private struct TaskID: Hashable {
        let page: Int
        let index: Int
    }
    @State private var checked: [TaskID: Bool] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ source: String, cache: PullRenderCache, description: Bool = false) {
        self.cache = cache
        self.source = source
        self.description = description
    }

    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @State private var rendered: RenderedMessage?
    @State private var visiblePages = 1

    var body: some View {
        let request = RenderRequest(source: source, theme: theme, preview: description && !expanded)
        return VStack(alignment: .leading, spacing: 0) {
            if let rendered, rendered.request.source == source {
                if description { descriptionBody(rendered) }
                else { blocks(rendered.pages, skipFirst: false) }
            } else if !source.isEmpty {
                // Reserve space for wrapped text while the worker prepares it.
                // A one-line placeholder mounts many offscreen cards at once.
                let lines = min(description ? 12 : 24, 1 + source.utf8.count / 96)
                Color.clear.frame(height: zoom(CGFloat(lines) * 20)).accessibilityHidden(true)
            }
        }
        .font(.conversation(size: zoom(12.5)))
        .foregroundStyle(theme.conversation.secondary)
        .task(id: request) {
            guard request != rendered?.request, !source.isEmpty,
                  let result = await cache.message(request), !Task.isCancelled else { return }
            if rendered?.request.source != source {
                visiblePages = 1
                checked = [:]
                expanded = false
                overflows = false
            }
            hangMonitor?.record(description ? .description : .comments)
            rendered = result
        }
    }

    @ViewBuilder
    private func descriptionBody(_ document: RenderedMessage) -> some View {
        let foldHeight = zoom(156)
        let pages = document.pages
        let first = pages.first?.first
        let summary = document.hasSummary
        let collapsible = expanded || document.truncated || pages.count > 1 || overflows
        let clipped = collapsible && !expanded
        if summary, let first, case .prose(let text, _) = first.content {
            messageText(text).font(.conversation(size: zoom(13))).foregroundStyle(theme.conversation.primary)
        }
        if !summary || pages.first?.count != 1 || pages.count > 1 || document.truncated {
            blocks(pages, skipFirst: summary)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: Bool.self) { $0.size.height > foldHeight } action: { taller in
                    if !expanded { overflows = taller }
                }
                .frame(maxHeight: expanded ? nil : foldHeight, alignment: .top)
                .clipped().contentShape(Rectangle())
                .padding(.top, summary ? zoom(16) : 0)
            if collapsible {
                Button {
                    withAnimation(WorkspaceMotion.panel(reduceMotion: reduceMotion)) { expanded.toggle() }
                } label: {
                    HStack(spacing: zoom(6)) {
                        Text(expanded ? "Collapse description" : "Show full description & checklist")
                        ConversationIcon(name: "ChevronDown").rotationEffect(.degrees(expanded ? 180 : 0))
                    }
                }
                .buttonStyle(PullActionStyle(.disclosure)).frame(maxWidth: .infinity)
                .padding(.top, zoom(expanded ? 20 : 56))
                .background(alignment: .top) {
                    if clipped {
                        LinearGradient(stops: [.init(color: .clear, location: 0),
                                               .init(color: theme.conversation.panel, location: 0.72)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: zoom(68)).offset(y: -zoom(40)).allowsHitTesting(false)
                    }
                }
            }
        }
    }

    private func blocks(_ pages: [[MarkdownBlock]], skipFirst: Bool) -> some View {
        VStack(alignment: .leading, spacing: zoom(description ? 6 : 8)) {
            ForEach(pages.prefix(visiblePages).indices, id: \.self) { page in
                let items = pages[page]
                let start = skipFirst && page == 0 ? 1 : 0
                ForEach(items.indices.dropFirst(start), id: \.self) { index in
                    let item = items[index]
                    let previous = index > start ? items[index - 1] : nil
                    if description && item.isTask {
                        if previous?.isTask != true {
                            checklist(items, startingAt: index, page: page)
                        }
                    } else if description && item.quote, case .prose(let text, _) = item.content {
                        messageText(text).font(.conversation(size: zoom(12))).foregroundStyle(theme.conversation.accentText)
                            .padding(.horizontal, zoom(14)).padding(.vertical, zoom(10))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.conversation.selection, in: RoundedRectangle(cornerRadius: zoom(12)))
                            .overlay { RoundedRectangle(cornerRadius: zoom(12)).strokeBorder(theme.conversation.divider) }
                            .padding(.top, zoom(10))
                    } else if !description && item.isParagraph && item.indent == 0 {
                        content(item.content)
                    } else {
                        HStack(spacing: zoom(6)) {
                            if description && item.isHeading && index + 1 < items.count && items[index + 1].isTask {
                                ConversationIcon(name: "ListChecks").foregroundStyle(theme.conversation.muted)
                            }
                            row(item)
                        }
                        .padding(.top, description && previous != nil && (item.isHeading ||
                            (item.isParagraph && previous?.isHeading == false)) ? zoom(10) : 0)
                    }
                }
            }
            if (!description || expanded) && visiblePages < pages.count {
                Button("Show more of message") { visiblePages += 1 }
                    .buttonStyle(.link).tint(theme.conversation.accentText).font(.conversation(size: zoom(11.5)))
            }
        }
    }

    private func checklist(_ items: [MarkdownBlock], startingAt start: Int, page: Int) -> some View {
        let end = items[start...].firstIndex { !$0.isTask } ?? items.endIndex
        let shape = RoundedRectangle(cornerRadius: zoom(12))
        return VStack(spacing: 0) {
            ForEach(start..<end, id: \.self) { index in
                if index != start { theme.conversation.subtle.frame(height: zoom(1)) }
                if case .task(let done) = items[index].marker, case .prose(let text, _) = items[index].content {
                    taskRow(text, done: done, key: TaskID(page: page, index: index))
                }
            }
        }.background(theme.conversation.card).clipShape(shape)
            .overlay { shape.strokeBorder(theme.conversation.subtle).allowsHitTesting(false) }
    }

    private func taskRow(_ text: AttributedString, done: Bool, key: TaskID) -> some View {
        let marked = checked[key] ?? done
        return Button { checked[key] = !marked } label: {
            HStack(spacing: zoom(10)) {
                Image(systemName: "checkmark").font(.conversation(size: zoom(11), weight: .bold))
                    .foregroundStyle(marked ? Color.black : Color.clear)
                    .frame(width: zoom(16), height: zoom(16))
                    .background(marked ? theme.pull.mint : Color.clear, in: RoundedRectangle(cornerRadius: zoom(5)))
                    .overlay { RoundedRectangle(cornerRadius: zoom(5)).strokeBorder(theme.conversation.divider) }
                Text(text).strikethrough(marked).font(.conversation(size: zoom(12)))
                    .foregroundStyle(marked ? theme.conversation.muted : theme.conversation.secondary)
            }
            .padding(.horizontal, zoom(12)).padding(.vertical, zoom(8))
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(Text(text)).accessibilityValue(marked ? "Completed" : "Incomplete")
            .help("Toggle locally for this review")
    }

    private func row(_ block: MarkdownBlock) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: zoom(description ? 8 : 6)) {
            if let marker = block.marker {
                listMarker(marker)
                    .frame(minWidth: zoom(description ? 6 : 16), alignment: .trailing)
            }
            content(block.content)
        }
        .padding(.leading, block.quote ? zoom(12) : 0)
        .overlay(alignment: .leading) {
            if block.quote {
                RoundedRectangle(cornerRadius: zoom(1))
                    .fill(theme.pull.blue.opacity(0.5)).frame(width: zoom(2))
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, CGFloat(block.indent) * 17)
    }

    @ViewBuilder
    private func listMarker(_ marker: MarkdownBlock.Marker) -> some View {
        switch marker {
        case .bullet:
            let offset = zoom(1)
            Circle().fill(theme.conversation.accent).frame(width: zoom(6), height: zoom(6))
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] + offset }.accessibilityHidden(true)
        case .number(let ordinal):
            Text("\(ordinal).").monospacedDigit().foregroundStyle(.secondary)
        case .task(let checked):
            Image(systemName: checked ? "checkmark.square.fill" : "square")
                .foregroundStyle(checked ? theme.pull.mint : Color.secondary)
                .accessibilityLabel(checked ? "Completed" : "Incomplete")
        }
    }

    @ViewBuilder
    private func content(_ content: MarkdownBlock.Content) -> some View {
        switch content {
        case .prose(let text, let heading):
            if description && heading != nil {
                Text(verbatim: String(text.characters)).textCase(.uppercase).tracking(zoom(0.63))
                    .font(.conversation(size: zoom(10.5), weight: .semibold))
                    .foregroundStyle(theme.conversation.muted).frame(minHeight: zoom(15.75))
                    .accessibilityAddTraits(.isHeader)
            } else if let heading {
                messageText(text).font(heading <= 2 ? zoom.font(.title3).weight(.semibold) : zoom.font(.headline))
                    .accessibilityAddTraits(.isHeader).padding(.top, zoom(3))
            } else {
                messageText(text)
            }
        case .code(let text, let language):
            VStack(alignment: .leading, spacing: zoom(6)) {
                if let language {
                    Text(language).font(zoom.font(.caption2).monospaced()).foregroundStyle(.secondary)
                }
                messageText(text).font(zoom.font(.callout).monospaced())
            }
            .padding(zoom(10)).frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.pull.inset, in: RoundedRectangle(cornerRadius: zoom(6)))
            .overlay { RoundedRectangle(cornerRadius: zoom(6)).strokeBorder(theme.pull.stroke).allowsHitTesting(false) }
        case .rule:
            Divider().padding(.vertical, zoom(3))
        case .table(let table):
            ScrollView(.horizontal) {
                // Fixed column widths don't need Grid's cross-row measurement.
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(table.rows) { row in
                        HStack(alignment: .top, spacing: 0) {
                            ForEach(0..<table.columns, id: \.self) { column in
                                messageText(row.cells[column] ?? AttributedString())
                                    .font(row.header ? zoom.font(.callout).weight(.semibold) : zoom.font(.callout))
                                    .padding(zoom(8))
                                    .frame(width: zoom(150), alignment: .leading)
                            }
                        }
                        .background(row.header ? theme.pull.rail : theme.pull.inset)
                    }
                }
                .background(theme.pull.stroke)
                .clipShape(RoundedRectangle(cornerRadius: zoom(6)))
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func messageText(_ text: AttributedString) -> some View {
        Text(text).tracking(zoom(0.08)).textSelection(.enabled).lineSpacing(zoom(5.3)).padding(.vertical, zoom(2.65))
            .fixedSize(horizontal: false, vertical: true)
            .tint(theme.pull.blue)
    }
}

private struct MarkdownBlock: Sendable {
    enum Marker: Sendable { case bullet, number(Int), task(Bool) }

    enum Content: Sendable {
        case prose(AttributedString, heading: Int?)
        case code(AttributedString, language: String?)
        case rule
        case table(Table)
    }

    struct Table: Sendable {
        struct Row: Identifiable, Sendable {
            let id: Int
            let header: Bool
            var cells: [Int: AttributedString] = [:]
        }

        let columns: Int
        let rows: [Row]
    }

    var content: Content
    var marker: Marker?
    var indent = 0
    var quote = false

    static let previewRows = 5

    var isTask: Bool {
        if case .task = marker { return true }
        return false
    }

    var isParagraph: Bool {
        if case .prose(_, nil) = content { return !quote && marker == nil }
        return false
    }

    var isHeading: Bool {
        if case .prose(_, .some) = content { return true }
        return false
    }

    var weight: Int {
        switch content {
        case .prose(let text, _), .code(let text, _): text.characters.count
        case .rule: 1
        case .table(let table): table.rows.reduce(0) { size, row in
            size + row.cells.values.reduce(0) { $0 + $1.characters.count + 30 }
        }
        }
    }

    static func render(_ request: RenderRequest) -> RenderedMessage {
        let source = request.source
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible
        )
        let text = (try? AttributedString(markdown: source, options: options)) ?? AttributedString(source)
        var parser = MarkdownBlocks(text: text, theme: request.theme, preview: request.preview)
        let blocks = parser.parse()
        let first = blocks.first
        return RenderedMessage(request: request, pages: pages(blocks), truncated: parser.truncated,
                               hasSummary: first?.isParagraph == true && (first?.weight ?? 0) < 800)
    }

    private static func pages(_ blocks: [Self]) -> [[Self]] {
        var pages: [[Self]] = []
        var page: [Self] = []
        var weight = 0
        for block in blocks {
            let blockWeight = block.weight
            if !page.isEmpty && (page.count >= 12 || weight + blockWeight > 2_400) {
                pages.append(page)
                page = []
                weight = 0
            }
            page.append(block)
            weight += blockWeight
        }
        if !page.isEmpty { pages.append(page) }
        return pages
    }
}

private struct MarkdownBlocks {
    let text: AttributedString
    let theme: AppTheme
    private var seenItems: Set<Int> = []

    private let preview: Bool
    private(set) var truncated = false

    init(text: AttributedString, theme: AppTheme, preview: Bool) {
        self.preview = preview
        self.text = text
        self.theme = theme
    }

    mutating func parse() -> [MarkdownBlock] {
        let runs = Array(text.runs[\.presentationIntent])
        var output: [MarkdownBlock] = []
        var index = 0
        while index < runs.count && !Task.isCancelled {
            // Twelve lines at the smallest heading size exceed the 156-point fold.
            // Don't construct the remainder of a collapsed checklist or table.
            if preview && (truncated || output.count >= 12) {
                truncated = true
                break
            }
            let (intent, range) = runs[index]
            let components = intent?.components ?? []
            if let table = components.last(where: {
                if case .table = $0.kind { return true }
                return false
            }),
               case .table(let columns) = table.kind {
                let end = runs[index...].firstIndex { run in
                    run.0?.components.contains(table) != true
                } ?? runs.endIndex
                output += tableBlocks(runs[index..<end], columns: columns.count)
                index = end
                continue
            }
            output += blocks(for: range, components: components)
            index += 1
        }
        return output
    }

    private mutating func blocks(for range: Range<AttributedString.Index>,
                                 components: [PresentationIntent.IntentType]) -> [MarkdownBlock] {
        let kind = components.first?.kind
        var block = MarkdownBlock(content: .rule)
        block.quote = components.contains { $0.kind == .blockQuote }
        if kind == .thematicBreak { return [block] }
        if case .codeBlock(let hint) = kind {
            let language = hint?.split(whereSeparator: \.isWhitespace).first.map(String.init)
            let syntax = CodeHighlighting(path: "snippet." + Self.extensionForLanguage(language), theme: theme)
            return Self.chunks(AttributedString(text[range])).map { part in
                let code = String(part.characters)
                let display = code.last?.isNewline == true ? String(code.dropLast()) : code
                return MarkdownBlock(content: .code(syntax.highlight(display), language: language), quote: block.quote)
            }
        }

        var content = inlineText(range)
        let lists = components.filter { $0.kind == .orderedList || $0.kind == .unorderedList }
        if let item = components.first(where: {
            if case .listItem = $0.kind { return true }
            return false
        }), case .listItem(let ordinal) = item.kind {
            block.indent = min(max(0, lists.count - 1), 4)
            if seenItems.insert(item.identity).inserted {
                block.marker = listMarker(for: &content, ordinal: ordinal, ordered: lists.first?.kind == .orderedList)
            } else {
                block.indent = min(lists.count, 4)
            }
        }
        let heading: Int?
        if case .header(let level) = kind {
            heading = level
        } else {
            heading = nil
        }
        return Self.chunks(content).enumerated().map { index, part in
            if index == 1 {
                if block.marker != nil { block.indent += 1 }
                block.marker = nil
            }
            block.content = .prose(part, heading: index == 0 ? heading : nil)
            return block
        }
    }

    private func listMarker(for content: inout AttributedString, ordinal: Int, ordered: Bool) -> MarkdownBlock.Marker {
        let prefix = String(content.characters.prefix(4)).lowercased()
        if prefix == "[x] " || prefix == "[ ] " {
            let end = content.characters.index(content.startIndex, offsetBy: 4)
            content.removeSubrange(content.startIndex..<end)
            return .task(prefix == "[x] ")
        }
        return ordered ? .number(ordinal) : .bullet
    }

    private func inlineText(_ range: Range<AttributedString.Index>) -> AttributedString {
        var content = AttributedString()
        let part = text[range]
        for run in part.runs {
            if Task.isCancelled { break }
            let intent = run.inlinePresentationIntent ?? []
            var span = AttributedString(text[run.range])
            if intent.contains(.blockHTML) || intent.contains(.inlineHTML) {
                let html = String(span.characters)
                let plain = html.replacingOccurrences(of: #"(?i)<br\s*/?>"#, with: "\n", options: .regularExpression)
                    .replacingOccurrences(of: #"(?s)<!--.*?-->|</?[A-Za-z][^>]*>"#, with: "", options: .regularExpression)
                content.append(AttributedString(intent.contains(.blockHTML) ? plain.trimmingCharacters(in: .newlines) : plain))
                continue
            }
            if intent.contains(.softBreak) {
                content.append(AttributedString("\n"))
                continue
            }
            span.presentationIntent = nil
            span.imageURL = nil
            if let url = run.link ?? run.imageURL, ["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? "") {
                span.link = url
            } else {
                span.link = nil
            }
            if intent.contains(.code) {
                // The conversation design displays inline backticks as part of the prose.
                span.inlinePresentationIntent = intent.subtracting(.code)
                span = AttributedString("`") + span + AttributedString("`")
            }
            content.append(span)
        }
        return content
    }

    private mutating func tableBlocks(_ runs: ArraySlice<(PresentationIntent?, Range<AttributedString.Index>)>,
                             columns: Int) -> [MarkdownBlock] {
        var rows: [MarkdownBlock.Table.Row] = []
        for (intent, range) in runs {
            if Task.isCancelled { break }
            guard let parts = intent?.components, parts.count >= 2,
                  case .tableCell(let column) = parts[0].kind else { continue }
            let row = parts[1]
            if rows.last?.id != row.identity {
                if preview && rows.count == MarkdownBlock.previewRows {
                    truncated = true
                    break
                }
                rows.append(.init(id: row.identity, header: row.kind == .tableHeaderRow))
            }
            rows[rows.count - 1].cells[column] = inlineText(range)
        }
        // Use selectable text for unusually wide tables or very large cells to bound grid layout.
        if columns > 12 || rows.contains(where: { row in row.cells.values.contains { $0.characters.count > 2_000 } }) {
            return rows.flatMap { row in
                row.cells.keys.sorted().flatMap { column in
                    Self.chunks(row.cells[column] ?? AttributedString()).map { MarkdownBlock(content: .prose($0, heading: nil)) }
                }
            }
        }
        return stride(from: 0, to: rows.count, by: 8).map { start in
            let rows = Array(rows[start..<min(start + 8, rows.count)])
            return MarkdownBlock(content: .table(.init(columns: columns, rows: rows)))
        }
    }

    private static func chunks(_ text: AttributedString) -> [AttributedString] {
        let characters = text.characters
        var start = text.startIndex
        var pieces: [AttributedString] = []
        while start < text.endIndex {
            var end = characters.index(start, offsetBy: 4_000, limitedBy: text.endIndex) ?? text.endIndex
            if end < text.endIndex {
                let nearby = characters.index(end, offsetBy: -450)
                if let newline = characters[nearby..<end].lastIndex(where: \.isNewline) {
                    end = characters.index(after: newline)
                }
            }
            pieces.append(AttributedString(text[start..<end]))
            start = end
        }
        return pieces
    }

    private static func extensionForLanguage(_ language: String?) -> String {
        switch language?.lowercased() {
        case "python": "py"
        case "javascript": "js"
        case "typescript": "ts"
        case "shell", "shellscript", "console": "sh"
        case "ruby": "rb"
        case "rust": "rs"
        case "kotlin": "kt"
        default: language ?? ""
        }
    }
}
