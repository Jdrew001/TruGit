import CryptoKit
import SwiftUI

struct ReviewFile: Identifiable, Sendable {
    let file: PullFile
    let fingerprint: String
    var id: String { file.filename }
    let folder: String
    let name: String

    init(_ file: PullFile) {
        self.file = file
        let path = file.filename as NSString
        folder = path.deletingLastPathComponent
        name = path.lastPathComponent
        // The blob identifies binary content. Include the patch because a new
        // comparison base can change the diff while keeping the head blob.
        let parts = [file.sha, file.status, file.previousFilename ?? "", String(file.additions),
                     String(file.deletions), file.patch ?? ""]
        let data = Data(parts.joined(separator: "\0").utf8)
        fingerprint = Data(SHA256.hash(data: data)).base64EncodedString()
    }

    nonisolated static func build(from files: [PullFile]) async -> [Self] {
        var seen = Set<String>()
        return files.compactMap { file in
            seen.insert(file.filename).inserted ? Self(file) : nil
        }
    }
}

struct PersonalFileReview: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let files: [ReviewFile]
    @AppStorage private var marks: Data
    @Binding var selection: String?
    @Binding private var reviewedCount: Int
    @State private var fileSearch = ""
    @State private var unreviewedOnly = false
    @State private var folderVisibility: [String: Bool] = [:]
    @State private var showingFiles = false
    @State private var previousSelections: [String] = []

    init(files: [ReviewFile], selection: Binding<String?>, login: String, repository: String, number: Int, reviewedCount: Binding<Int>) {
        self.files = files
        _selection = selection
        _reviewedCount = reviewedCount
        let key = "personalFileReview.v1/\(login.lowercased())/\(repository.lowercased())/\(number)"
        _marks = AppStorage(wrappedValue: Data(), key)
    }

    private var search: String { fileSearch.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var savedMarks: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: marks)) ?? [:]
    }

    var body: some View {
        let saved = savedMarks
        let remaining = files.filter { !isReviewed($0, in: saved) }
        let current = currentFile(remaining: remaining)

        VStack(alignment: .leading, spacing: 0) {
            reviewProgress(count: files.count - remaining.count, previous: previousFile(before: current),
                           next: nextUnreviewed(after: current, in: remaining))
            if let current {
                GeometryReader { geometry in
                    let wide = geometry.size.width >= zoom(640)
                    HStack(spacing: 0) {
                        if wide {
                            fileNavigator(current: current, saved: saved)
                                .frame(width: min(zoom(252), geometry.size.width * 0.34))
                            Divider()
                        }
                        diffPane(current: current, saved: saved, compact: !wide)
                    }
                }
            }
        }
        .onChange(of: files.count - remaining.count, initial: true) { _, count in reviewedCount = count }
        .onChange(of: current?.id) {
            if let current { folderVisibility[current.folder] = true }
        }
    }

    private func isReviewed(_ file: ReviewFile, in saved: [String: String]) -> Bool {
        saved[file.id] == file.fingerprint
    }

    private func currentFile(remaining: [ReviewFile]) -> ReviewFile? {
        files.first { $0.id == selection } ?? remaining.first ?? files.first
    }

    private func previousFile(before current: ReviewFile?) -> ReviewFile? {
        guard let current else { return nil }
        for path in previousSelections.reversed() where path != current.id {
            if let previous = files.first(where: { $0.id == path }) { return previous }
        }
        guard let index = files.firstIndex(where: { $0.id == current.id }), index > 0 else { return nil }
        return files[index - 1]
    }

    private func nextUnreviewed(after current: ReviewFile?, in remaining: [ReviewFile]) -> ReviewFile? {
        guard let current, let index = files.firstIndex(where: { $0.id == current.id }) else { return nil }
        let pending = Set(remaining.map(\.id))
        return files.dropFirst(index + 1).first { pending.contains($0.id) } ?? remaining.first { $0.id != current.id }
    }

    private func reviewProgress(count: Int, previous: ReviewFile?, next: ReviewFile?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: zoom(8)) {
                progressLabel(count)
                progressMeter(count)
                Spacer(minLength: zoom(8))
                reviewNavigation(count: count, previous: previous, next: next).fixedSize()
            }
            VStack(alignment: .leading, spacing: zoom(5)) {
                HStack(spacing: zoom(8)) {
                    progressLabel(count)
                    progressMeter(count)
                }
                reviewNavigation(count: count, previous: previous, next: next)
            }
        }
        .padding(.horizontal, zoom(12)).padding(.vertical, zoom(7))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.pull.rail)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func progressLabel(_ count: Int) -> some View {
        Text("\(count) of \(files.count) reviewed")
            .font(zoom.font(.caption).monospacedDigit()).foregroundStyle(.secondary)
            .fixedSize()
    }

    private func progressMeter(_ count: Int) -> some View {
        ProgressView(value: Double(count), total: Double(files.count))
            .progressViewStyle(.linear).tint(theme.pull.mint)
            .frame(minWidth: zoom(30), idealWidth: zoom(90), maxWidth: zoom(110))
            .accessibilityLabel("Personal review progress")
            .animation(WorkspaceMotion.panel(reduceMotion: reduceMotion), value: count)
    }

    private func reviewNavigation(count: Int, previous: ReviewFile?, next: ReviewFile?) -> some View {
        HStack(spacing: zoom(8)) {
            if let previous {
                reviewButton("Previous", icon: "arrow.left") { showPrevious(previous) }
                    .help("Show the previous file")
            }
            if count < files.count {
                reviewButton(next == nil ? "Finish review" : "Next unreviewed",
                             icon: next == nil ? "checkmark" : "arrow.right", action: advanceReview)
                    .help(next == nil ? "Mark the last file as reviewed" : "Mark this file as reviewed and open the next unreviewed file")
            }
        }
    }

    private func reviewButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(zoom.font(.caption).weight(.medium))
                .padding(.vertical, zoom(2))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .foregroundStyle(theme.pull.blue)
    }

    private func advanceReview() {
        var saved = savedMarks
        let remaining = files.filter { !isReviewed($0, in: saved) }
        guard !remaining.isEmpty, let current = currentFile(remaining: remaining) else { return }

        let next = nextUnreviewed(after: current, in: remaining)
        saved[current.id] = current.fingerprint
        guard let data = try? JSONEncoder().encode(saved) else { return }
        marks = data
        if next != nil { previousSelections.append(current.id) }
        focusFile(next ?? current)
    }

    private func showPrevious(_ file: ReviewFile) {
        if let index = previousSelections.lastIndex(of: file.id) {
            previousSelections.removeSubrange(index...)
        }
        focusFile(file)
    }

    private func focusFile(_ file: ReviewFile) {
        fileSearch = ""
        folderVisibility[file.folder] = true
        selection = file.id
    }

    private func markUnreviewed(_ file: ReviewFile) {
        setViewed(false, file: file)
    }

    private func setViewed(_ viewed: Bool, file: ReviewFile) {
        var saved = savedMarks
        saved[file.id] = viewed ? file.fingerprint : nil
        if let data = try? JSONEncoder().encode(saved) { marks = data }
    }

    private func matchingFiles(saved: [String: String]) -> [ReviewFile] {
        let query = search
        return files.filter { item in
            guard !unreviewedOnly || !isReviewed(item, in: saved) else { return false }
            return query.isEmpty || item.id.localizedStandardContains(query) ||
                item.file.previousFilename?.localizedStandardContains(query) == true
        }
    }

    private func fileNavigator(current: ReviewFile, saved: [String: String]) -> some View {
        let matching = matchingFiles(saved: saved)
        let groups = Dictionary(grouping: matching, by: \.folder)
        return VStack(alignment: .leading, spacing: 0) {
            navigatorControls(count: matching.count)
            Divider()
            if matching.isEmpty {
                Text(search.isEmpty ? "All files reviewed" : "No matching files")
                    .font(zoom.font(.callout)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: zoom(3)) {
                            ForEach(groups.keys.sorted(), id: \.self) { folder in
                                folderGroup(folder, items: groups[folder, default: []], current: current, saved: saved)
                            }
                        }
                        .padding(zoom(8))
                    }
                    .onChange(of: current.id) { _, file in proxy.scrollTo(file) }
                }
            }
        }
        .background(theme.pull.rail)
    }

    private func navigatorControls(count: Int) -> some View {
        VStack(alignment: .leading, spacing: zoom(6)) {
            HStack(spacing: zoom(6)) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Find a file", text: $fileSearch, prompt: Text("Filter files…"))
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Find a file")
                if !fileSearch.isEmpty {
                    Button("Clear file search", systemImage: "xmark.circle.fill") { fileSearch = "" }
                        .buttonStyle(.plain).labelStyle(.iconOnly).foregroundStyle(.secondary)
                }
            }
            .font(zoom.font(.caption))
            .padding(.horizontal, zoom(7)).padding(.vertical, zoom(5))
            .background(theme.pull.inset, in: RoundedRectangle(cornerRadius: zoom(5)))
            .overlay {
                RoundedRectangle(cornerRadius: zoom(5)).strokeBorder(theme.pull.stroke).allowsHitTesting(false)
            }
            Picker("Review status", selection: $unreviewedOnly) {
                Text("All (\(files.count))").tag(false)
                Text("Remaining").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().controlSize(.small)
            if !search.isEmpty {
                Text("\(count) matching").font(zoom.font(.caption2).monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(zoom(10))
    }

    @ViewBuilder
    private func folderGroup(_ folder: String, items: [ReviewFile], current: ReviewFile, saved: [String: String]) -> some View {
        let title = folder.isEmpty ? "Repository root" : folder
        let searching = !search.isEmpty
        let expanded = searching || (folderVisibility[folder] ?? (files.count <= 20 || folder == current.folder))
        let remaining = items.count { !isReviewed($0, in: saved) }

        if searching {
            folderHeading(title, count: items.count, remaining: remaining)
        } else {
            Button {
                folderVisibility[folder] = !expanded
            } label: {
                HStack(spacing: zoom(5)) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: zoom(8), weight: .semibold)).frame(width: zoom(9))
                        .rotationEffect(.degrees(expanded ? 0 : -90))
                        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: expanded)
                    folderHeading(title, count: items.count, remaining: remaining)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue("\(expanded ? "Expanded" : "Collapsed"), \(remaining) of \(items.count) unreviewed")
        }
        if expanded {
            ForEach(items) { item in
                fileRow(item, current: current, reviewed: isReviewed(item, in: saved))
                    .id(item.id)
            }
        }
    }

    private func folderHeading(_ title: String, count: Int, remaining: Int) -> some View {
        HStack(spacing: zoom(5)) {
            Label(title, systemImage: "folder")
                .lineLimit(1).truncationMode(.middle).help(title)
            Spacer(minLength: zoom(3))
            if remaining == 0 {
                Image(systemName: "checkmark.circle").foregroundStyle(theme.pull.mint)
            }
            Text(count, format: .number).monospacedDigit()
        }
        .font(zoom.font(.caption).weight(.medium)).foregroundStyle(.secondary)
        .padding(.horizontal, zoom(4)).padding(.vertical, zoom(5))
    }

    private func fileRow(_ item: ReviewFile, current: ReviewFile, reviewed: Bool) -> some View {
        let selected = item.id == current.id
        return Button {
            if !selected { previousSelections.append(current.id) }
            selection = item.id
            showingFiles = false
        } label: {
            HStack(spacing: zoom(7)) {
                Image(systemName: item.statusIcon)
                    .foregroundStyle(statusColor(item))
                    .frame(width: zoom(15))
                Text(item.name)
                    .font(zoom.font(.caption).monospaced())
                    .strikethrough(reviewed)
                    .foregroundStyle(reviewed ? Color.secondary : selected ? theme.pull.blue : .primary)
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: zoom(3))
                if reviewed {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.pull.mint)
                } else {
                    changeTotals(item.file).font(zoom.font(.caption2))
                }
            }
            .padding(.horizontal, zoom(7)).padding(.vertical, zoom(5))
            .foregroundStyle(.primary)
            .contentShape(Rectangle())
            .background(selected ? theme.pull.blue.opacity(0.17) : .clear, in: RoundedRectangle(cornerRadius: zoom(5)))
        }
        .buttonStyle(.plain).help(item.id)
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: selected)
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: reviewed)
        .contextMenu {
            if reviewed { Button("Mark as unreviewed") { markUnreviewed(item) } }
        }
        .accessibilityLabel(item.id)
        .accessibilityValue("\(item.statusTitle), \(reviewed ? "Reviewed" : "Unreviewed")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func diffPane(current: ReviewFile, saved: [String: String], compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            fileHeader(current, saved: saved, compact: compact)
            Divider()
            if let patch = current.file.patch, !patch.isEmpty {
                PatchText(text: patch, path: current.id)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ContentUnavailableView("No text diff", systemImage: "doc",
                                       description: Text("GitHub did not provide a text diff for this file."))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func fileHeader(_ current: ReviewFile, saved: [String: String], compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: zoom(5)) {
            HStack(spacing: zoom(8)) {
                if compact {
                    Button("Browse files", systemImage: "list.bullet") { showingFiles.toggle() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .popover(isPresented: $showingFiles, arrowEdge: .bottom) {
                            fileNavigator(current: current, saved: saved)
                                .frame(width: zoom(296), height: zoom(325))
                        }
                        .help("Browse files")
                        .accessibilityLabel("Browse files")
                }
                filePath(current)
                Spacer(minLength: 0)
                viewedButton(current, reviewed: isReviewed(current, in: saved))
            }
            if let previous = current.file.previousFilename, previous != current.id {
                Text("From \(previous)").font(zoom.font(.caption)).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).help(previous).textSelection(.enabled)
            }
        }
        .padding(.horizontal, zoom(10)).padding(.vertical, zoom(6))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.pull.rail)
    }

    private func filePath(_ current: ReviewFile) -> some View {
        HStack(spacing: zoom(6)) {
            Image(systemName: current.statusIcon)
                .foregroundStyle(statusColor(current))
                .help(current.statusTitle)
            let folder = current.folder.isEmpty ? "" : current.folder + "/"
            (Text(folder).foregroundStyle(.secondary) + Text(current.name).fontWeight(.semibold))
                .font(zoom.font(.caption).monospaced())
                .lineLimit(1).truncationMode(.middle).help(current.id)
                .textSelection(.enabled)
            changeTotals(current.file).font(zoom.font(.caption2))
        }
        .font(zoom.font(.caption))
    }

    private func viewedButton(_ file: ReviewFile, reviewed: Bool) -> some View {
        Button {
            selection = file.id
            setViewed(!reviewed, file: file)
        } label: {
            Label("Viewed", systemImage: reviewed ? "checkmark.circle.fill" : "checkmark")
                .font(zoom.font(.caption).weight(.medium))
                .foregroundStyle(reviewed ? theme.pull.mint : Color.primary)
                .padding(.horizontal, zoom(7)).padding(.vertical, zoom(4))
                .background(reviewed ? theme.pull.mint.opacity(0.13) : Color.primary.opacity(0.055), in: Capsule())
        }
        .buttonStyle(.plain).fixedSize()
        .accessibilityAddTraits(reviewed ? .isSelected : [])
        .help(reviewed ? "Mark this file unreviewed" : "Mark this file as viewed")
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: reviewed)
    }

    private func statusColor(_ item: ReviewFile) -> Color {
        switch item.file.status {
        case "added": theme.patch.addition
        case "removed": theme.patch.deletion
        case "renamed", "copied": theme.pull.violet
        default: theme.pull.blue
        }
    }

    private func changeTotals(_ file: PullFile) -> some View {
        HStack(spacing: zoom(5)) {
            if file.additions > 0 { Text("+\(file.additions)").foregroundStyle(theme.patch.addition) }
            if file.deletions > 0 { Text("−\(file.deletions)").foregroundStyle(theme.patch.deletion) }
        }
        .monospacedDigit().fixedSize()
    }
}

private extension ReviewFile {
    var statusTitle: String { file.status == "removed" ? "Deleted" : file.status.capitalized }

    var statusIcon: String {
        switch file.status {
        case "added": "plus.square"
        case "removed": "minus.square"
        case "renamed": "arrow.right.square"
        case "copied": "square.on.square"
        default: "doc.text"
        }
    }
}
