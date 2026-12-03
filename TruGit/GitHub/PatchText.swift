import AppKit
import SwiftUI

struct PatchText: View {
    let text: String
    let path: String
    var compact = false

    var body: some View {
        PatchEditor(text: text, path: path, compact: compact)
            .id(PatchIdentity(text: text, path: path))
    }

    private struct PatchIdentity: Hashable { let text: String; let path: String }
}

private struct PatchEditor: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let text: String
    let path: String
    let compact: Bool
    @AppStorage("wrapPullRequestDiffLines") private var wrap = false
    @State private var changesOnly = false
    @State private var previous: [PatchPage.Cursor] = []
    @State private var cursor: PatchPage.Cursor?
    @State private var page: PatchPage?
    @State private var editorWidth: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            toolbar
            Divider()
            if let page {
                if compact {
                    canvas(page)
                } else {
                    ScrollView {
                        canvas(page)
                    }
                    .id(page.start.index)
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                }
            } else {
                ProgressView().controlSize(.small)
                    .frame(maxWidth: .infinity).padding(zoom(16))
            }
        }
        .background(theme.patch.editor)
        .task(id: cursor) {
            let result = await PatchPage.render(text, path: path, from: cursor ?? .init(startOf: text))
            if !Task.isCancelled { page = result }
        }
    }

    @ViewBuilder
    private func canvas(_ page: PatchPage) -> some View {
        if wrap && !compact {
            rows(page)
        } else {
            ScrollView(.horizontal) {
                rows(page).frame(minWidth: editorWidth, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { editorWidth = $0 }
        }
    }

    private var toolbar: some View {
        HStack(spacing: zoom(9)) {
            HStack(spacing: 0) {
                Text("Old").frame(width: PatchLineView.numberWidth)
                Text("New").frame(width: PatchLineView.numberWidth)
            }
            .font(.system(size: zoom(10), weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.leading, zoom(2))
            Spacer(minLength: 0)
            if let page, !previous.isEmpty || page.next != nil {
                pagination(page)
            }
            if !compact {
                Button("Changes only", systemImage: "line.3.horizontal.decrease") { changesOnly.toggle() }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(changesOnly ? theme.pull.blue : Color.secondary)
                    .help(changesOnly ? "Show surrounding lines" : "Show changed lines only")
                    .accessibilityAddTraits(changesOnly ? .isSelected : [])
                Button("Wrap lines", systemImage: "arrow.turn.down.left") { wrap.toggle() }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(wrap ? theme.pull.blue : Color.secondary)
                    .help(wrap ? "Turn off line wrapping" : "Wrap long lines")
                    .accessibilityAddTraits(wrap ? .isSelected : [])
            }
            Button("Copy patch", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
            .labelStyle(.iconOnly).foregroundStyle(.secondary).help("Copy patch")
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .padding(.trailing, zoom(10))
        .frame(height: zoom(30))
        .background(theme.patch.gutter)
    }

    private func pagination(_ page: PatchPage) -> some View {
        HStack(spacing: zoom(6)) {
            Button("Previous patch page", systemImage: "chevron.left") {
                if let last = previous.popLast() { cursor = last }
            }
            .labelStyle(.iconOnly).disabled(previous.isEmpty)
            Text("Page \(previous.count + 1)").font(zoom.font(.caption).monospacedDigit())
            Button("Next patch page", systemImage: "chevron.right") {
                if let next = page.next {
                    previous.append(page.start)
                    cursor = next
                }
            }
            .labelStyle(.iconOnly).disabled(page.next == nil)
        }
        .foregroundStyle(.secondary)
        .disabled(page.start != (cursor ?? PatchPage.Cursor(startOf: text)))
    }

    private func rows(_ page: PatchPage) -> some View {
        let lines = changesOnly ? page.lines.filter { $0.kind != .context } : page.lines
        return VStack(spacing: 0) {
            ForEach(lines) { line in
                PatchLineView(line: line, wrap: wrap && !compact)
            }
            if lines.isEmpty && changesOnly {
                Text("No changed lines on this page")
                    .font(zoom.font(.caption)).foregroundStyle(.secondary).padding(zoom(12))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("pull-request-diff")
    }
}

private struct PatchLineView: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    static let numberWidth: CGFloat = 43
    let line: PatchPage.Line
    let wrap: Bool

    var body: some View {
        switch line.kind {
        case .hunk:
            hunkHeading
        case .note:
            Text(line.code)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: !wrap, vertical: true)
                .textSelection(.enabled)
                .padding(.horizontal, zoom(11)).padding(.vertical, zoom(5))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.patch.gutter)
                .font(.system(size: zoom(11), weight: .medium, design: .monospaced))
        case .added, .removed, .context:
            codeLine
        }
    }

    private var hunkHeading: some View {
        let raw = String(line.code.characters)
        let hunk = PatchHunkHeading(raw)
        return HStack(alignment: .firstTextBaseline, spacing: zoom(10)) {
            Text(hunk?.lines ?? raw)
                .font(zoom.font(.caption).weight(.semibold)).foregroundStyle(theme.pull.blue)
                .fixedSize(horizontal: !wrap, vertical: true)
            if let section = hunk?.section {
                Text(section)
                    .font(zoom.font(.caption).monospaced()).foregroundStyle(.secondary)
                    .lineLimit(wrap ? 2 : 1)
                    .fixedSize(horizontal: !wrap, vertical: true)
            }
        }
        .textSelection(.enabled)
        .padding(.horizontal, zoom(11)).padding(.vertical, zoom(6))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.patch.hunk)
        .help(raw)
    }

    private var codeLine: some View {
        HStack(alignment: .top, spacing: 0) {
            HStack(spacing: 0) {
                lineNumber(line.before)
                lineNumber(line.after)
            }
            .padding(.leading, zoom(2))
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
            Text(marker)
                .frame(width: zoom(22))
                .foregroundStyle(accent)
                .accessibilityHidden(true)
            Text(line.code.characters.isEmpty ? AttributedString(" ") : line.code)
                .foregroundStyle(theme.patch.code)
                .fixedSize(horizontal: !wrap, vertical: true)
                .textSelection(.enabled)
                .padding(.trailing, zoom(12))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: zoom(12), design: .monospaced))
        .padding(.vertical, zoom(3))
        .background(line.kind == .added ? theme.patch.added : line.kind == .removed ? theme.patch.removed : theme.patch.editor)
        .overlay(alignment: .leading) {
            if line.kind != .context { Rectangle().fill(accent.opacity(0.65)).frame(width: zoom(2)) }
        }
        .overlay(alignment: .leading) {
            Rectangle().fill(theme.pull.stroke).frame(width: 1).offset(x: zoom(Self.numberWidth * 2 + 2))
                .allowsHitTesting(false)
        }
    }

    private func lineNumber(_ number: Int?) -> some View {
        Text(number.map(String.init) ?? "")
            .font(.system(size: zoom(10), design: .monospaced))
            .frame(width: zoom(Self.numberWidth - 7), alignment: .trailing)
            .padding(.trailing, zoom(7))
            .padding(.top, zoom(1))
    }

    private var marker: String {
        switch line.kind {
        case .added: "+"
        case .removed: "−"
        default: " "
        }
    }

    private var accent: Color { line.kind == .added ? theme.patch.addition : theme.patch.deletion }
}

private struct PatchHunkHeading {
    let lines: String
    let section: String?

    init?(_ header: String) {
        let parts = header.split(separator: " ", maxSplits: 4)
        guard parts.count >= 4, parts[3] == "@@",
              let before = Self.range(parts[1]), let after = Self.range(parts[2]) else { return nil }
        if after.isEmpty {
            lines = Self.description(before, side: "Old")
        } else {
            lines = Self.description(after, side: "New")
        }
        section = parts.count > 4 ? String(parts[4]).trimmingCharacters(in: .whitespaces) : nil
    }

    private static func range(_ token: Substring) -> Range<Int>? {
        let parts = token.dropFirst().split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = parts.first, let start = Int(first), start >= 0,
              let count = parts.count == 1 ? 1 : Int(parts[1]), count >= 0, start <= Int.max - count
        else { return nil }
        return start..<(start + count)
    }

    private static func description(_ range: Range<Int>, side: String) -> String {
        range.count <= 1 ? "\(side) line \(range.lowerBound)" : "\(side) lines \(range.lowerBound)–\(range.upperBound - 1)"
    }
}

struct PatchPage: Sendable {
    enum Kind: Equatable, Sendable { case hunk, added, removed, context, note }

    struct Cursor: Equatable, Sendable {
        let index: String.Index
        var before: Int?
        var after: Int?
        var continuing: Kind?

        init(startOf text: String) { index = text.startIndex }

        fileprivate init(index: String.Index, before: Int?, after: Int?, continuing: Kind?) {
            self.index = index
            self.before = before
            self.after = after
            self.continuing = continuing
        }
    }

    struct Line: Identifiable, Sendable {
        let id: Int
        let kind: Kind
        let before: Int?
        let after: Int?
        let code: AttributedString
    }

    let start: Cursor
    let next: Cursor?
    let lines: [Line]

    // Preserve both line counters if a generated line spans more than one page.
    nonisolated static func render(_ text: String, path: String, from start: Cursor) async -> Self {
        let syntax = CodeHighlighting(path: path)
        var cursor = start
        var lines: [Line] = []
        var bytesRemaining = 32_768
        // Start the next page before a short remaining budget could split a hunk range.
        while cursor.index < text.endIndex && lines.count < 180 && bytesRemaining >= 128 {
            let segment = readSegment(text, at: cursor.index, budget: bytesRemaining)
            let kind = cursor.continuing ?? classify(segment.text)
            if kind == .hunk, cursor.continuing == nil {
                let starts = GitDiff.hunkStarts(in: segment.text)
                cursor.before = starts?.before
                cursor.after = starts?.after
            }
            lines.append(highlight(segment.text, kind: kind, cursor: cursor, syntax: syntax, id: lines.count))
            cursor = advance(cursor, to: segment.end, kind: kind, lineComplete: segment.complete)
            bytesRemaining -= segment.bytes
        }
        return Self(start: start, next: cursor.index < text.endIndex ? cursor : nil, lines: lines)
    }

    private static func classify(_ text: Substring) -> Kind {
        if text.hasPrefix("@@ ") { return .hunk }
        switch text.first {
        case "+": return .added
        case "-": return .removed
        case " ": return .context
        default: return .note
        }
    }

    private static func highlight(_ text: Substring, kind: Kind, cursor: Cursor, syntax: CodeHighlighting, id: Int) -> Line {
        guard kind != .hunk && kind != .note else {
            return Line(id: id, kind: kind, before: nil, after: nil, code: AttributedString(text))
        }
        let firstSegment = cursor.continuing == nil
        let code = firstSegment ? text.dropFirst() : text
        let before = firstSegment && kind != .added ? cursor.before : nil
        let after = firstSegment && kind != .removed ? cursor.after : nil
        return Line(id: id, kind: kind, before: before, after: after,
                    code: syntax.highlight(code.replacingOccurrences(of: "\t", with: "    ")))
    }

    private static func advance(_ cursor: Cursor, to end: String.Index, kind: Kind, lineComplete: Bool) -> Cursor {
        guard lineComplete else {
            return Cursor(index: end, before: cursor.before, after: cursor.after, continuing: kind)
        }
        let oldIncrement = kind == .context || kind == .removed ? 1 : 0
        let newIncrement = kind == .context || kind == .added ? 1 : 0
        return Cursor(index: end, before: cursor.before.map { $0 + oldIncrement },
                      after: cursor.after.map { $0 + newIncrement }, continuing: nil)
    }

    private static func readSegment(_ text: String, at start: String.Index, budget: Int)
        -> (text: Substring, end: String.Index, bytes: Int, complete: Bool) {
        var end = start
        var bytes = 0
        while end < text.endIndex && bytes < min(8_192, budget) {
            let character = text[end]
            bytes += character.utf8.count
            if character == "\n" || character == "\r\n" {
                return (text[start..<end], text.index(after: end), bytes, true)
            }
            text.formIndex(after: &end)
        }
        return (text[start..<end], end, bytes, end == text.endIndex)
    }
}
