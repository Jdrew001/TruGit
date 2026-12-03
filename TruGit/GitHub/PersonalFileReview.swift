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
    @Environment(\.appTheme) private var theme
    let files: [ReviewFile]
    @AppStorage private var marks: Data
    @Binding var selection: String?
    @State private var fileSearch = ""
    @State private var unreviewedOnly = false
    @State private var folderVisibility: [String: Bool] = [:]
    @State private var showingFiles = false

    init(files: [ReviewFile], selection: Binding<String?>, login: String, repository: String, number: Int) {
        self.files = files
        _selection = selection
        let key = "personalFileReview.v1/\(login.lowercased())/\(repository.lowercased())/\(number)"
        _marks = AppStorage(wrappedValue: Data(), key)
    }

    private var search: String { fileSearch.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let saved = (try? JSONDecoder().decode([String: String].self, from: marks)) ?? [:]
        let remaining = files.filter { !isReviewed($0, in: saved) }
        let current = files.first { $0.id == selection } ?? remaining.first ?? files.first

        VStack(alignment: .leading, spacing: 0) {
            reviewProgress(count: files.count - remaining.count, next: nextUnreviewed(after: current, in: remaining))
            if let current {
                GeometryReader { geometry in
                    let wide = geometry.size.width >= 640
                    HStack(spacing: 0) {
                        if wide {
                            fileNavigator(current: current, saved: saved)
                                .frame(width: min(280, max(218, geometry.size.width * 0.29)))
                            Divider()
                        }
                        diffPane(current: current, saved: saved, compact: !wide)
                    }
                }
            }
        }
        .onChange(of: current?.id) {
            if let current { folderVisibility[current.folder] = true }
        }
    }

    private func isReviewed(_ file: ReviewFile, in saved: [String: String]) -> Bool {
        saved[file.id] == file.fingerprint
    }

    private func nextUnreviewed(after current: ReviewFile?, in remaining: [ReviewFile]) -> ReviewFile? {
        guard let current, let index = files.firstIndex(where: { $0.id == current.id }) else { return nil }
        let pending = Set(remaining.map(\.id))
        return files.dropFirst(index + 1).first { pending.contains($0.id) } ?? remaining.first { $0.id != current.id }
    }

    private func reviewProgress(count: Int, next: ReviewFile?) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: count == files.count ? "checkmark.circle.fill" : "checklist")
                    .foregroundStyle(theme.pull.mint)
                    .accessibilityHidden(true)
                Text("\(count) of \(files.count) reviewed").font(.callout.weight(.semibold))
                Spacer(minLength: 8)
                Button("Next unreviewed", systemImage: "arrow.right") {
                    fileSearch = ""
                    selection = next?.id
                }
                .buttonStyle(.borderless)
                .disabled(next == nil)
            }
            .padding(.horizontal, 14).padding(.vertical, 7)
            ProgressView(value: Double(count), total: Double(files.count))
                .progressViewStyle(.linear).tint(theme.pull.mint)
                .accessibilityLabel("Personal review progress")
        }
        .background(theme.pull.rail)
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
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(groups.keys.sorted(), id: \.self) { folder in
                                folderGroup(folder, items: groups[folder, default: []], current: current, saved: saved)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: current.id) { _, file in proxy.scrollTo(file) }
                }
            }
        }
        .background(theme.pull.rail)
    }

    private func navigatorControls(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Changed files").font(.subheadline.weight(.semibold))
                Spacer()
                Text(count == files.count ? "\(count)" : "\(count) of \(files.count)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Find a file", text: $fileSearch)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Find a file")
                if !fileSearch.isEmpty {
                    Button("Clear file search", systemImage: "xmark.circle.fill") { fileSearch = "" }
                        .buttonStyle(.plain).labelStyle(.iconOnly).foregroundStyle(.secondary)
                }
            }
            .padding(7)
            .background(theme.pull.inset, in: RoundedRectangle(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5).strokeBorder(theme.pull.stroke).allowsHitTesting(false)
            }
            Picker("Review status", selection: $unreviewedOnly) {
                Text("All files").tag(false)
                Text("Unreviewed").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().controlSize(.small)
        }
        .padding(10)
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
                HStack(spacing: 5) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8, weight: .semibold)).frame(width: 9)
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
                fileRow(item, selected: item.id == current.id, reviewed: isReviewed(item, in: saved))
                    .id(item.id)
            }
        }
    }

    private func folderHeading(_ title: String, count: Int, remaining: Int) -> some View {
        HStack(spacing: 5) {
            Label(title, systemImage: "folder")
                .lineLimit(1).truncationMode(.middle).help(title)
            Spacer(minLength: 3)
            if remaining == 0 {
                Image(systemName: "checkmark.circle").foregroundStyle(theme.pull.mint)
            }
            Text(count, format: .number).monospacedDigit()
        }
        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
        .padding(.horizontal, 4).padding(.vertical, 5)
    }

    private func fileRow(_ item: ReviewFile, selected: Bool, reviewed: Bool) -> some View {
        Button {
            selection = item.id
            showingFiles = false
        } label: {
            HStack(spacing: 7) {
                Image(systemName: item.statusIcon)
                    .foregroundStyle(statusColor(item))
                    .frame(width: 15)
                Text(item.name).font(.callout).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 3)
                if reviewed {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.pull.mint)
                } else {
                    changeTotals(item.file).font(.caption2)
                }
            }
            .padding(.horizontal, 7).padding(.vertical, 6)
            .foregroundStyle(.primary)
            .contentShape(Rectangle())
            .background(selected ? theme.pull.blue.opacity(0.17) : .clear, in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain).help(item.id)
        .accessibilityLabel(item.id)
        .accessibilityValue("\(item.statusTitle), \(reviewed ? "Reviewed" : "Unreviewed")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func diffPane(current: ReviewFile, saved: [String: String], compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if compact {
                HStack {
                    Button("Browse files", systemImage: "list.bullet") { showingFiles.toggle() }
                        .buttonStyle(.borderless)
                        .popover(isPresented: $showingFiles, arrowEdge: .bottom) {
                            fileNavigator(current: current, saved: saved)
                                .frame(width: 320, height: 325)
                        }
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(theme.pull.rail)
                Divider()
            }
            fileHeader(current, saved: saved)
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

    private func fileHeader(_ current: ReviewFile, saved: [String: String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(current.name).font(.headline.monospaced())
                .lineLimit(1).truncationMode(.middle)
                .textSelection(.enabled)
            if !current.folder.isEmpty {
                Text(current.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).help(current.id)
                    .textSelection(.enabled)
            }
            if let previous = current.file.previousFilename, previous != current.id {
                Text("From \(previous)").font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).help(previous).textSelection(.enabled)
            }
            HStack(spacing: 10) {
                Label(current.statusTitle, systemImage: current.statusIcon)
                    .foregroundStyle(statusColor(current))
                    .lineLimit(1)
                changeTotals(current.file)
                Spacer(minLength: 4)
                Toggle("Reviewed", isOn: Binding(get: { isReviewed(current, in: saved) }, set: { marked in
                    selection = current.id
                    var updated = saved
                    updated[current.id] = marked ? current.fingerprint : nil
                    if let data = try? JSONEncoder().encode(updated) { marks = data }
                }))
                .toggleStyle(.checkbox)
                .help("Save your review progress on this Mac")
            }
            .font(.caption)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.pull.inset)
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
        HStack(spacing: 5) {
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
