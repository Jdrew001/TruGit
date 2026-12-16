import AppKit
import SwiftUI

// Freeze the inspector's visible order for the lifetime of the sheet.
struct QuickLookFiles: Identifiable {
    let files: [CommitFile]
    var index: Int
    var current: CommitFile { files[index] }
    var id: String { current.id }

    init(_ files: [CommitFile], selected: CommitFile) {
        if let index = files.firstIndex(where: { $0.id == selected.id }) {
            self.files = files
            self.index = index
        } else {
            self.files = [selected]
            self.index = 0
        }
    }
}

struct QuickLookDiff: View {
    @Environment(\.workspaceViewport) private var viewport
    @Environment(\.dismiss) private var dismiss
    let root: URL
    let commit: GitCommit
    @State var selection: QuickLookFiles
    let open: (CommitFile) -> Void
    @State private var expanded = false
    @State private var layout: DiffLayout = .unified

    var body: some View {
        let file = selection.current
        let source: DiffRequest.Source = file.unchanged ? .unchanged(commit) : .commit(commit)
        let request = DiffRequest(root: root, path: file.path, originalPath: file.originalPath, source: source)
        let controls = QuickLookControls(index: $selection.index, count: selection.files.count,
                                        expanded: $expanded, layout: $layout) {
            dismiss()
            open(file)
        }
        // A committed file is immutable. Only changing files should restart the load.
        DiffView(selection: DiffSelection(request: request, sources: [source]),
                 snapshotID: nil, chooseSource: { _ in }, close: { dismiss() }, preview: controls)
            .id(file.id)
            .frame(width: viewport.width - (expanded ? 24 : min(180, viewport.width * 0.12)),
                   height: viewport.height - (expanded ? 32 : min(160, viewport.height * 0.16)))
    }
}

struct QuickLookControls {
    @Binding var index: Int
    let count: Int
    @Binding var expanded: Bool
    @Binding var layout: DiffLayout
    let open: () -> Void
}

struct DiffView: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let selection: DiffSelection
    let snapshotID: UUID?
    let chooseSource: (DiffRequest.Source) -> Void
    let close: () -> Void
    var preview: QuickLookControls?

    @AppStorage(PreferenceKey.diffLayout) private var savedLayout: DiffLayout = .split
    @AppStorage(PreferenceKey.diffWrapLines) private var wrapsLines = true
    @State private var presentation: DiffPresentation?
    @State private var error: String?
    @State private var selectedHunk = 0

    private var request: DiffRequest { selection.request }
    private var layout: Binding<DiffLayout> { preview?.$layout ?? $savedLayout }
    private var syntax: CodeHighlighting { CodeHighlighting(path: request.path, theme: theme) }

    var body: some View {
        VStack(spacing: 0) {
            header
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.patch.editor)
        .onExitCommand(perform: close)
        .task(id: snapshotID) {
            presentation = nil
            error = nil
            do {
                let diff = try await GitDiff.read(request)
                let preparation = Task.detached(priority: .userInitiated) { try DiffPresentation(diff) }
                let loaded = try await withTaskCancellationHandler {
                    try await preparation.value
                } onCancel: {
                    preparation.cancel()
                }
                try Task.checkCancellation()
                presentation = loaded
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let presentation, !presentation.diff.rows.isEmpty {
            DiffCodePane(presentation: presentation, labels: request.source.labels, syntax: syntax,
                         layout: layout.wrappedValue, wrapsLines: wrapsLines,
                         selectedHunk: preview == nil ? nil : selectedHunk)
        } else if presentation?.diff.isTooLarge == true {
            ContentUnavailableView("Diff Preview Too Large", systemImage: "doc",
                                   description: Text("This file has too much changed text to preview in TruGit."))
        } else if let presentation {
            ContentUnavailableView(presentation.diff.isBinary ? "Binary File Changed" : "No Text Changes",
                                   systemImage: "doc")
        } else if let error {
            GitErrorDetails(title: "Couldn’t read diff", message: error)
                .frame(maxWidth: zoom(560)).padding()
        } else {
            ProgressView("Reading diff…")
        }
    }

    @ViewBuilder
    private var header: some View {
        if let preview {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: zoom(10)) {
                    previewHeading(preview)
                    controls
                    previewActions(preview)
                }
                VStack(spacing: zoom(5)) {
                    previewHeading(preview)
                    HStack(spacing: zoom(6)) {
                        controls
                        Spacer(minLength: 0)
                        previewActions(preview)
                    }
                }
            }
            .padding(.horizontal, zoom(12))
            .padding(.vertical, zoom(8))
            .background(theme.workspace.panel)
            .overlay(alignment: .bottom) { theme.workspace.divider.frame(height: 1) }
        } else {
            inlineHeader
        }
    }

    private func previewHeading(_ preview: QuickLookControls) -> some View {
        HStack(spacing: zoom(6)) {
            if preview.count > 1 {
                DiffToolbarButton(symbol: "chevron.left", title: "Previous file") {
                    preview.index = max(0, preview.index - 1)
                }
                .disabled(preview.index == 0)
                .keyboardShortcut(.leftArrow, modifiers: .option)
                .help("Previous file (⌥←)")
                Text("\(preview.index + 1) / \(preview.count)")
                    .font(zoom.font(.caption).monospacedDigit())
                    .foregroundStyle(.secondary).fixedSize()
                    .accessibilityLabel("File \(preview.index + 1) of \(preview.count)")
                DiffToolbarButton(symbol: "chevron.right", title: "Next file") {
                    preview.index = min(preview.count - 1, preview.index + 1)
                }
                .disabled(preview.index + 1 == preview.count)
                .keyboardShortcut(.rightArrow, modifiers: .option)
                .help("Next file (⌥→)")
                Divider().frame(height: zoom(16)).padding(.horizontal, zoom(3))
            }
            fileHeading
            Spacer(minLength: 0)
            if let count = presentation?.hunks.count, count > 1 {
                DiffToolbarButton(symbol: "chevron.up", title: "Previous hunk") { selectedHunk -= 1 }
                    .disabled(selectedHunk == 0)
                    .keyboardShortcut(.upArrow, modifiers: .option)
                    .help("Previous hunk (⌥↑)")
                Text("Hunk \(selectedHunk + 1) / \(count)")
                    .font(zoom.font(.caption).monospacedDigit())
                    .foregroundStyle(.secondary).fixedSize()
                    .accessibilityLabel("Hunk \(selectedHunk + 1) of \(count)")
                DiffToolbarButton(symbol: "chevron.down", title: "Next hunk") { selectedHunk += 1 }
                    .disabled(selectedHunk + 1 == count)
                    .keyboardShortcut(.downArrow, modifiers: .option)
                    .help("Next hunk (⌥↓)")
            }
        }
    }

    private func previewActions(_ preview: QuickLookControls) -> some View {
        HStack(spacing: zoom(5)) {
            DiffToolbarButton(symbol: "arrow.up.forward.square", title: "Open in main view",
                              label: "Open", action: preview.open)
                .keyboardShortcut(.return, modifiers: .command)
                .help("Open in main view (⌘Return)")
            Divider().frame(height: zoom(16)).padding(.horizontal, zoom(3))
            DiffToolbarButton(symbol: preview.expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                              title: preview.expanded ? "Restore Quick Look size" : "Expand Quick Look") {
                preview.expanded.toggle()
            }
            DiffToolbarButton(symbol: "xmark", title: "Close Quick Look", action: close)
                .keyboardShortcut(.cancelAction)
        }
        .fixedSize()
    }

    private var inlineHeader: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: zoom(12)) {
                fileHeading
                Spacer(minLength: 0)
                controls
            }
            VStack(alignment: .leading, spacing: zoom(6)) {
                fileHeading
                controls
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: zoom(6)) {
                fileHeading
                HStack(spacing: zoom(6)) {
                    comparisonPicker
                    Spacer(minLength: 0)
                    compactControls
                }
            }
        }
        .padding(.horizontal, zoom(12))
        .padding(.vertical, zoom(7))
        .frame(minHeight: zoom(40))
        .background(theme.workspace.sidebar)
        .overlay(alignment: .bottom) { theme.workspace.divider.frame(height: 1) }
    }

    private var fileHeading: some View {
        let path = formatPath(request.path, original: request.originalPath)
        return HStack(spacing: zoom(7)) {
            if preview == nil {
                DiffToolbarButton(symbol: "chevron.left", title: "Back to changed files", action: close)
            }
            Image(systemName: "doc.text").foregroundStyle(theme.workspace.accent)
                .accessibilityHidden(true)
            if request.originalPath == nil {
                Text(filePathLabel).lineLimit(1).truncationMode(.head).help(path)
            } else {
                Text(path).lineLimit(1).truncationMode(.middle).help(path)
            }
        }
        .font(.system(size: zoom(12), design: .monospaced))
    }

    private var filePathLabel: AttributedString {
        let directory = (request.path as NSString).deletingLastPathComponent
        var label = AttributedString(directory.isEmpty ? "" : directory + "/")
        label.foregroundColor = .secondary
        var name = AttributedString((request.path as NSString).lastPathComponent)
        name.font = .system(size: zoom(12), weight: .semibold, design: .monospaced)
        label.append(name)
        return label
    }

    private var controls: some View {
        HStack(spacing: zoom(5)) {
            comparisonPicker
            layoutPicker.pickerStyle(.segmented).labelsHidden().controlSize(.small)
                .tint(theme.workspace.accent)
            DiffToolbarButton(symbol: "text.alignleft", title: wrapsLines ? "Disable line wrap" : "Wrap lines",
                              selected: wrapsLines) { wrapsLines.toggle() }
            DiffToolbarButton(symbol: "document.on.document", title: "Copy file path") {
                copyGitText(request.path)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private var comparisonPicker: some View {
        if selection.sources.count > 1 {
            Picker("Comparison", selection: Binding(get: { request.source }, set: { chooseSource($0) })) {
                ForEach(selection.sources, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().controlSize(.small)
            .tint(theme.workspace.accent)
        }
    }

    private var layoutPicker: some View {
        Picker("Diff layout", selection: layout) {
            ForEach(DiffLayout.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
    }

    private var compactControls: some View {
        AppMenu {
            for choice in DiffLayout.allCases {
                AppMenuItem(choice.rawValue, isSelected: layout.wrappedValue == choice) { layout.wrappedValue = choice }
            }
            AppMenuItem.divider
            AppMenuItem("Wrap lines", systemImage: "text.alignleft", isSelected: wrapsLines) { wrapsLines.toggle() }
            AppMenuItem("Copy file path", systemImage: "doc.on.doc") { copyGitText(request.path) }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .fixedSize()
        .accessibilityLabel("Diff options")
        .help("Diff options")
    }
}

enum DiffLayout: String, CaseIterable {
    case split = "Split"
    case unified = "Unified"
}

private struct DiffToolbarButton: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let symbol: String
    let title: String
    var selected = false
    var label: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: zoom(5)) {
                Image(systemName: symbol)
                if let label { Text(label) }
            }
            .font(.system(size: zoom(11), weight: .medium))
            .foregroundStyle(selected ? theme.workspace.accent : .secondary)
            .padding(.horizontal, label == nil ? 0 : zoom(7))
            .frame(minWidth: zoom(24), minHeight: zoom(24))
            .contentShape(Rectangle())
            .background(Color.primary.opacity(selected ? 0.1 : 0.045),
                        in: RoundedRectangle(cornerRadius: zoom(6)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .help(title)
    }
}

private struct DiffPresentation: Sendable {
    let diff: GitDiff
    let unified: [GitDiff.Row]
    let unifiedHunkIDs: [Int: Int]
    let hunks: [(split: Int, unified: Int)]
    let additions: Int
    let removals: Int
    let longestLine: Int

    init(_ diff: GitDiff) throws {
        self.diff = diff
        var unified: [GitDiff.Row] = []
        var unifiedHunkIDs: [Int: Int] = [:]
        var hunks: [(split: Int, unified: Int)] = []
        var removed: [GitDiff.Line] = []
        var added: [GitDiff.Line] = []
        var additions = 0
        var removals = 0
        var longestLine = 0
        func append(_ content: GitDiff.Row.Content) {
            unified.append(.init(id: unified.count, content: content))
        }
        func flushChanges() {
            for line in removed { append(.lines(before: line, after: nil)) }
            for line in added { append(.lines(before: nil, after: line)) }
            removed.removeAll(keepingCapacity: true)
            added.removeAll(keepingCapacity: true)
        }
        for row in diff.rows {
            try Task.checkCancellation()
            switch row.content {
            case .hunk:
                flushChanges()
                if diff.hunkLines[row.id] != nil {
                    unifiedHunkIDs[unified.count] = row.id
                    hunks.append((row.id, unified.count))
                }
                append(row.content)
            case .lines(let before, let after):
                longestLine = max(longestLine, Self.lineColumns(before), Self.lineColumns(after))
                if before?.change == .context || after?.change == .context {
                    flushChanges()
                    append(row.content)
                    continue
                }
                if let before { removed.append(before); removals += 1 }
                if let after { added.append(after); additions += 1 }
            }
        }
        flushChanges()
        self.unified = unified
        self.unifiedHunkIDs = unifiedHunkIDs
        self.hunks = hunks
        self.additions = additions
        self.removals = removals
        self.longestLine = longestLine
    }

    private static func lineColumns(_ line: GitDiff.Line?) -> Int {
        guard let line else { return 0 }
        return line.text.utf16.reduce(into: 0) { total, unit in
            if unit == 9 { total += 4 }
            else { total += unit < 128 ? 1 : 2 }
        }
    }
}

private struct DiffCodePane: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let presentation: DiffPresentation
    let labels: (before: String, after: String)
    let syntax: CodeHighlighting
    let layout: DiffLayout
    let wrapsLines: Bool
    let selectedHunk: Int?

    private var hunkRow: Int? {
        guard let selectedHunk, presentation.hunks.indices.contains(selectedHunk) else { return nil }
        let hunk = presentation.hunks[selectedHunk]
        return layout == .split ? hunk.split : hunk.unified
    }

    var body: some View {
        GeometryReader { geometry in
            let gutterWidth: CGFloat = layout == .split ? 62 : 100
            let minimumCellWidth = wrapsLines ? 0 : zoom(gutterWidth + CGFloat(presentation.longestLine) * 7)
            let totalWidth = max(geometry.size.width, minimumCellWidth * (layout == .split ? 2 : 1))
            let columnWidth = max(0, (totalWidth - 1) / 2)
            ScrollViewReader { scroll in
                ScrollView(wrapsLines ? .vertical : [.vertical, .horizontal]) {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            ForEach(rows) { row in
                                diffRow(row, columnWidth: columnWidth)
                            }
                        } header: {
                            comparisonHeader(columnWidth: columnWidth)
                        }
                    }
                    .frame(width: totalWidth, alignment: .leading)
                }
                .onChange(of: hunkRow) { _, row in
                    guard let row else { return }
                    // Leave room for the pinned comparison header above the destination.
                    let offset = min(0.5, zoom(36) / max(1, geometry.size.height - zoom(28)))
                    scroll.scrollTo(row, anchor: UnitPoint(x: 0, y: offset))
                }
            }
        }
    }

    private var rows: [GitDiff.Row] {
        layout == .split ? presentation.diff.rows : presentation.unified
    }

    private func comparisonHeader(columnWidth: CGFloat) -> some View {
        Group {
            if layout == .split {
                HStack(spacing: 0) {
                    columnTitle(labels.before).frame(width: columnWidth)
                    theme.workspace.divider.frame(width: 1)
                    HStack(spacing: zoom(8)) {
                        columnTitle(labels.after)
                        changeCounts.padding(.trailing, zoom(10))
                    }
                    .frame(width: columnWidth)
                }
            } else {
                HStack {
                    columnTitle(labels.before + " → " + labels.after)
                    changeCounts.padding(.trailing, zoom(10))
                }
            }
        }
        .frame(height: zoom(28))
        .background(theme.patch.gutter)
        .overlay(alignment: .bottom) { theme.workspace.divider.frame(height: 1) }
    }

    private func columnTitle(_ title: String) -> some View {
        Text(title)
            .font(zoom.font(.caption).monospaced().weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1).truncationMode(.middle)
            .padding(.horizontal, zoom(10))
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(title)
    }

    private var changeCounts: some View {
        HStack(spacing: zoom(6)) {
            if presentation.additions > 0 {
                Text("+\(presentation.additions)").foregroundStyle(theme.patch.addition)
                    .accessibilityLabel("\(presentation.additions) additions")
            }
            if presentation.removals > 0 {
                Text("−\(presentation.removals)").foregroundStyle(theme.patch.deletion)
                    .accessibilityLabel("\(presentation.removals) deletions")
            }
        }
        .font(zoom.font(.caption).monospacedDigit())
        .fixedSize()
    }

    @ViewBuilder
    private func diffRow(_ row: GitDiff.Row, columnWidth: CGFloat) -> some View {
        switch row.content {
        case .hunk(let title):
            let id = layout == .split ? row.id : presentation.unifiedHunkIDs[row.id]
            hunkHeading(title, lines: id.flatMap { presentation.diff.hunkLines[$0] })
                .background(row.id == hunkRow && presentation.hunks.count > 1
                            ? theme.workspace.accent.opacity(0.12) : Color.clear)
        case .lines(let before, let after):
            if layout == .split {
                HStack(alignment: .top, spacing: 1) {
                    DiffCodeLine(before: nil, line: before, syntax: syntax, wraps: wrapsLines)
                        .frame(width: columnWidth)
                    DiffCodeLine(before: nil, line: after, syntax: syntax, wraps: wrapsLines)
                        .frame(width: columnWidth)
                }
                .fixedSize(horizontal: false, vertical: true)
                .overlay { theme.workspace.divider.frame(width: 1).allowsHitTesting(false) }
            } else {
                DiffCodeLine(before: before, line: after ?? before, syntax: syntax, wraps: wrapsLines,
                             unified: true, afterNumber: after?.number)
            }
        }
    }

    private func hunkHeading(_ title: String, lines: [String]?) -> some View {
        HStack(spacing: zoom(7)) {
            Text(title)
                .font(zoom.font(.caption).monospaced())
                .foregroundStyle(theme.workspace.accent)
                .lineLimit(1)
                .textSelection(.enabled)
            Spacer(minLength: 0)
            if let lines {
                Button("Copy hunk") { copyGitText(lines.joined(separator: "\n") + "\n") }
                    .font(zoom.font(.caption))
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .padding(.horizontal, zoom(10)).padding(.vertical, zoom(4))
        .background(theme.patch.hunk)
    }
}

private struct DiffCodeLine: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let before: GitDiff.Line?
    let line: GitDiff.Line?
    let syntax: CodeHighlighting
    let wraps: Bool
    var unified = false
    var afterNumber: Int?

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if unified { lineNumber(before?.number) }
            lineNumber(unified ? afterNumber : line?.number)
            Text(marker)
                .fontWeight(.semibold)
                .foregroundStyle(changeColor)
                .frame(width: zoom(16))
                .accessibilityHidden(true)
            Text(syntax.highlight(line?.text.replacingOccurrences(of: "\t", with: "    ") ?? ""))
                .foregroundStyle(theme.patch.code)
                .lineLimit(wraps ? nil : 1)
                .fixedSize(horizontal: !wraps, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(.trailing, zoom(8))
        }
        .font(.system(size: zoom(11.5), design: .monospaced))
        .padding(.vertical, zoom(2))
        .frame(minHeight: zoom(20), alignment: .topLeading)
        .background(rowColor)
    }

    private func lineNumber(_ value: Int?) -> some View {
        Text(value.map(String.init) ?? "")
            .foregroundStyle(.secondary)
            .padding(.trailing, zoom(5))
            .frame(width: zoom(38), alignment: .trailing)
            .background(alignment: .trailing) { theme.workspace.divider.frame(width: 1) }
            .accessibilityHidden(true)
    }

    private var marker: String {
        switch line?.change {
        case .added: "+"
        case .removed: "−"
        default: ""
        }
    }

    private var changeColor: Color {
        switch line?.change {
        case .added: theme.patch.addition
        case .removed: theme.patch.deletion
        default: .clear
        }
    }

    private var rowColor: Color {
        switch line?.change {
        case .removed: theme.patch.removed
        case .added: theme.patch.added
        case .context: theme.patch.editor
        case nil: theme.patch.gutter
        }
    }
}
