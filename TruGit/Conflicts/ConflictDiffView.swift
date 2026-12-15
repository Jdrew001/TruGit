import SwiftUI

struct ConflictResolutionWorkspace: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let root: URL
    let integration: GitIntegration
    let operation: String?
    let branch: String
    let snapshotID: UUID
    let changes: [FileChange]
    @Environment(\.repositoryActivity) private var activity
    let busy: Bool
    var initialPath: String? = nil
    let leave: () -> Void
    let save: (GitConflict, ConflictResolution) -> Void
    let continueIntegration: () -> Void
    let skipIntegration: () -> Void
    let abortIntegration: () -> Void

    @State private var selectedPath: String?
    @State private var conflictPaths: Set<String> = []
    @State private var edits: [String: ConflictEditorState] = [:]
    @State private var confirmation: Confirmation?
    @State private var rebaseOperation: String?
    @State private var stepID: String?

    private enum Confirmation: String, Identifiable {
        case abort, skip, leave
        var id: String { rawValue }
    }

    private var unresolved: [String] {
        changes.filter { $0.staged == .conflict }.map(\.path).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var body: some View {
        HStack(spacing: 0) {
            fileRail
            theme.workspace.divider.frame(width: 1)
            content
        }
        .background(theme.workspace.history)
        .onChange(of: unresolved, initial: true) { _, paths in reconcile(paths) }
        .onChange(of: initialPath) { _, path in
            if let path, unresolved.contains(path) { select(path) }
        }
        .task(id: integration) { await describeRebase() }
        .task(id: snapshotID) { await readStep() }
        .onExitCommand(perform: requestLeave)
        .workspaceConfirmation(item: $confirmation, decision: conflictDecision)
    }

    private func conflictDecision(_ item: Confirmation) -> WorkspaceDecision {
        switch item {
        case .leave:
            WorkspaceDecision(title: "Leave the conflict resolver?",
                              message: "Staged resolutions are kept. Unsaved conflict drafts will be discarded.",
                              actions: [.init(title: "Discard Conflict Drafts", destructive: true, perform: leave)])
        case .skip:
            WorkspaceDecision(title: "Skip this commit and its changes?", icon: "forward.end",
                              actions: [.init(title: "Skip commit", destructive: true, enabled: !busy) {
                                  if !busy { skipIntegration() }
                              }])
        case .abort:
            WorkspaceDecision(title: "Abort \(integration.title)?",
                              message: "Git will discard conflict resolutions from this \(integration.rawValue).",
                              actions: [.init(title: "Abort \(integration.title)", destructive: true, enabled: !busy) {
                                  if !busy { abortIntegration() }
                              }])
        }
    }

    private func requestLeave() {
        let hasDrafts = edits.values.contains { edit in
            edit.fileChoice != nil || edit.draft.map { !$0.choices.isEmpty || $0.hasManualEdits } == true
        }
        if hasDrafts { confirmation = .leave } else { leave() }
    }

    private func reconcile(_ paths: [String]) {
        let remaining = Set(paths)
        conflictPaths.formUnion(remaining)
        edits = edits.filter { remaining.contains($0.key) }
        if let selectedPath, remaining.contains(selectedPath) { return }
        selectedPath = initialPath.flatMap { remaining.contains($0) ? $0 : nil } ?? paths.first
    }

    private func readStep() async {
        let marker: String
        switch integration {
        case .rebase, .squashPick: marker = "REBASE_HEAD"
        case .cherryPick: marker = "CHERRY_PICK_HEAD"
        case .revert: marker = "REVERT_HEAD"
        case .merge: return
        }
        guard let output = try? await GitRepository.git(["rev-parse", "--verify", "--quiet", marker],
                                                        in: root, accepting: [0, 1]),
              !Task.isCancelled else { return }
        let id = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return }
        if let stepID, stepID != id { conflictPaths = Set(unresolved) }
        stepID = id
    }

    private func describeRebase() async {
        guard integration == .rebase, operation == nil,
              let output = try? await GitRepository.git(["rev-parse", "--absolute-git-dir"], in: root),
              !Task.isCancelled else { return }
        let gitDirectory = URL(fileURLWithPath: String(decoding: output.dropLast(), as: UTF8.self), isDirectory: true)
        let onto = ["rebase-merge/onto", "rebase-apply/onto"].lazy.compactMap {
            try? String(contentsOf: gitDirectory.appendingPathComponent($0), encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }.first
        guard let onto, [40, 64].contains(onto.count), onto.utf8.allSatisfy({
            (48...57).contains($0) || (97...102).contains($0)
        }) else { return }

        let refs = try? await GitRepository.git([
            "for-each-ref", "--points-at=" + onto, "--format=%(refname:short)", "refs/remotes/"
        ], in: root)
        guard !Task.isCancelled else { return }
        let remotes = refs.map { String(decoding: $0, as: UTF8.self).split(whereSeparator: \.isNewline) } ?? []
        let target = remotes.count == 1 ? String(remotes[0]) : String(onto.prefix(7))
        rebaseOperation = "Rebase onto " + target
    }

    private func select(_ path: String) {
        withAnimation(WorkspaceMotion.selection(reduceMotion: reduceMotion)) { selectedPath = path }
    }

    private var fileRail: some View {
        let active = Set(unresolved)
        return VStack(alignment: .leading, spacing: 0) {
            railHeading
            theme.workspace.divider.frame(height: 1)
            Text("Conflicted Files (\(conflictPaths.union(active).count))")
                .font(.system(size: zoom(10.5), weight: .semibold)).tracking(zoom(0.7))
                .textCase(.uppercase).foregroundStyle(.secondary)
                .padding(.horizontal, zoom(13)).padding(.top, zoom(11))
            WorkspaceScrollView {
                LazyVStack(spacing: zoom(3)) {
                    ForEach(conflictPaths.union(active).sorted { $0.localizedStandardCompare($1) == .orderedAscending }, id: \.self) { path in
                        fileRow(path, pending: active.contains(path))
                    }
                }
                .padding(zoom(9))
            }
            theme.workspace.divider.frame(height: 1)
            railFooter
        }
        .frame(width: zoom(248))
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.workspace.sidebar)
    }

    private var railHeading: some View {
        let total = conflictPaths.union(unresolved).count
        let resolved = max(0, total - unresolved.count)
        let title = operation ?? rebaseOperation ?? integration.title
        return VStack(alignment: .leading, spacing: zoom(10)) {
            Button(action: requestLeave) {
                Label("Back to Workspace", systemImage: "chevron.left")
                    .font(.system(size: zoom(11.5), weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.workspace.accent)
            VStack(alignment: .leading, spacing: zoom(5)) {
                Text(title)
                    .font(.system(size: zoom(10.5), weight: .semibold)).tracking(0.7)
                    .textCase(.uppercase).foregroundStyle(theme.pull.amber)
                    .lineLimit(2).help(title)
                Text("Resolve Merge Conflicts")
                    .font(.system(size: zoom(14), weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: zoom(5)) {
                Text(total == 0 ? "No unresolved files" : "Resolved \(resolved) of \(total)")
                    .font(.system(size: zoom(11.5), weight: .medium)).monospacedDigit()
                    .foregroundStyle(.secondary)
                ProgressView(value: Double(resolved), total: Double(max(1, total)))
                    .tint(theme.patch.addition)
                    .accessibilityLabel("Files resolved")
            }
        }
        .padding(zoom(13))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func fileRow(_ path: String, pending: Bool) -> some View {
        let selected = path == selectedPath
        let name = (path as NSString).lastPathComponent
        let directory = (path as NSString).deletingLastPathComponent
        return Button { select(path) } label: {
            HStack(alignment: .top, spacing: zoom(8)) {
                Image(systemName: pending ? "doc.text" : "checkmark.circle.fill")
                    .foregroundStyle(pending ? selected ? theme.workspace.accent : .secondary : theme.patch.addition)
                    .frame(width: zoom(14))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: zoom(3)) {
                    Text(name)
                        .font(.system(size: zoom(12), weight: selected ? .medium : .regular, design: .monospaced))
                        .lineLimit(1).truncationMode(.middle)
                    if !directory.isEmpty {
                        Text(directory).font(.system(size: zoom(10.5), design: .monospaced))
                            .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer(minLength: 0)
                if pending, let remaining = edits[path]?.draft?.remaining {
                    Text(remaining.formatted())
                        .font(.system(size: zoom(10.5), weight: .medium, design: .monospaced))
                        .foregroundStyle(remaining > 0 ? theme.pull.amber : theme.patch.addition)
                        .padding(.horizontal, zoom(5))
                        .background(Color.primary.opacity(0.07), in: Capsule())
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, zoom(7)).padding(.vertical, zoom(7))
            .frame(minHeight: zoom(31))
            .contentShape(Rectangle())
        }
        .buttonStyle(InspectorFileRowStyle(selected: selected))
        .disabled(!pending || busy)
        .accessibilityLabel(path + (pending ? ", Conflict" : ", Resolved"))
        .accessibilityValue(edits[path]?.draft.map { "\($0.remaining) unresolved hunks" } ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(path)
    }

    private var railFooter: some View {
        VStack(alignment: .leading, spacing: zoom(7)) {
            Button {
                guard unresolved.isEmpty, !busy else { return }
                continueIntegration()
            } label: {
                let continuing = activity == .continueIntegration
                Text(continuing ? "Continuing…" : "Continue \(integration.title)")
                    .actionGlimmer(continuing)
                    .font(.system(size: zoom(12), weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: zoom(24))
            }
            .buttonStyle(.borderedProminent)
            .tint(theme.workspace.commitButton)
            .disabled(!unresolved.isEmpty || busy)
            HStack {
                Button(zoomed: "Abort…", progress: activity == .abortIntegration ? "Aborting…" : nil) { confirmation = .abort }
                Spacer(minLength: 0)
                if integration != .merge {
                    Button(zoomed: "Skip commit…", progress: activity == .skipIntegration ? "Skipping…" : nil) { confirmation = .skip }
                }
            }
            .buttonStyle(.borderless)
            .disabled(busy)
        }
        .padding(zoom(11))
    }

    @ViewBuilder
    private var content: some View {
        if let path = selectedPath, let file = changes.first(where: { $0.path == path && $0.staged == .conflict }) {
            let request = DiffRequest(root: root, path: path, originalPath: file.originalPath, source: .workingTree(.conflict))
            ConflictDiffView(request: request, integration: integration, branch: branch, snapshotID: snapshotID,
                             busy: busy, save: save, close: requestLeave, retained: binding(for: path), embedded: true,
                             advanceFile: nextFile(after: path))
                .id(path)
        } else {
            ContentUnavailableView("No Unresolved Files", systemImage: "checkmark.circle",
                                   description: Text("Continue \(integration.title.lowercased()) to complete this step."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func binding(for path: String) -> Binding<ConflictEditorState> {
        Binding(get: { edits[path] ?? ConflictEditorState() }, set: { edits[path] = $0 })
    }

    private func nextFile(after path: String) -> (() -> Void)? {
        let paths = unresolved
        guard paths.count > 1, let index = paths.firstIndex(of: path) else { return nil }
        let next = paths[(index + 1) % paths.count]
        return { select(next) }
    }
}

struct ConflictEditorState {
    var document: GitConflict?
    var draft: MergeDraft?
    var fileChoice: ConflictChoice?
    var failure: String?
    var stale = false
    var selectedLines: [Int: ConflictSelectedLines] = [:]
}

struct ConflictSelectedLines {
    var current: Set<Int> = []
    var incoming: Set<Int> = []

    init(hunk: ConflictHunk, choice: ConflictChoice?) {
        if choice == .left || choice == .both { current = Set(0..<ConflictLines.count(hunk.left)) }
        if choice == .right || choice == .both { incoming = Set(0..<ConflictLines.count(hunk.right)) }
    }

    mutating func toggle(_ index: Int, inCurrent: Bool) {
        if inCurrent {
            if !current.insert(index).inserted { current.remove(index) }
        } else {
            if !incoming.insert(index).inserted { incoming.remove(index) }
        }
    }

    func result(for hunk: ConflictHunk) -> Data {
        var data = Data()
        append(current, from: hunk.left, to: &data)
        append(incoming, from: hunk.right, to: &data)
        return data
    }

    private func append(_ selected: Set<Int>, from source: Data, to result: inout Data) {
        var start = source.startIndex
        for index in 0..<ConflictLines.count(source) {
            let end = source[start...].firstIndex(of: 10).map { $0 + 1 } ?? source.endIndex
            if selected.contains(index) { result.append(source[start..<end]) }
            start = end
        }
    }
}

struct ConflictDiffView: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let request: DiffRequest
    let integration: GitIntegration
    let branch: String
    let snapshotID: UUID
    @Environment(\.repositoryActivity) private var activity
    let busy: Bool
    let save: (GitConflict, ConflictResolution) -> Void
    let close: () -> Void
    var retained: Binding<ConflictEditorState>? = nil
    var embedded = false
    var advanceFile: (() -> Void)? = nil

    @State private var local = ConflictEditorState()
    @State private var layout: Layout = .hunks
    @State private var activeHunk: Int?
    @State private var hunkPaneFraction: CGFloat = 0.53
    @State private var focusEditor: UUID?
    @State private var reloadRequest = UUID()
    @State private var confirmsReload = false

    private enum Layout: String, CaseIterable { case hunks = "Hunks", split = "Split", merged = "Merged" }
    private struct Reload: Equatable {
        let snapshot: UUID
        let request: UUID
    }

    private var state: ConflictEditorState {
        get { retained?.wrappedValue ?? local }
        nonmutating set {
            if let retained { retained.wrappedValue = newValue } else { local = newValue }
        }
    }

    private var canSave: Bool {
        !busy && !state.stale && (state.draft.map { $0.remaining == 0 } ?? (state.fileChoice != nil))
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if state.stale { staleBanner }
            if let failure = state.failure {
                GitErrorDetails(title: state.document == nil ? "Couldn’t read conflict" : "Couldn’t refresh conflict", message: failure)
                    .frame(maxWidth: zoom(560)).padding(zoom(9))
            }
            if let document = state.document {
                if let text = document.text, !text.hunks.isEmpty {
                    textContent(document: document, text: text)
                } else {
                    wholeFile(document)
                }
            } else if state.failure == nil {
                ProgressView("Reading conflict…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(theme.workspace.history)
        .onExitCommand(perform: close)
        .task(id: Reload(snapshot: snapshotID, request: reloadRequest)) { await reload() }
        .workspaceConfirmation(isPresented: $confirmsReload,
            decision: WorkspaceDecision(title: "Discard the draft and reload the file?", icon: "arrow.clockwise",
                actions: [.init(title: "Discard Draft and Reload", destructive: true, perform: discardDraftAndReload)]))
    }

    private func discardDraftAndReload() {
        state = ConflictEditorState()
        activeHunk = nil
        focusEditor = nil
        reloadRequest = UUID()
    }

    private func reload() async {
        do {
            let loaded = try await GitConflict.read(path: request.path, in: request.root)
            try Task.checkCancellation()
            var updated = state
            updated.failure = nil
            if let document = updated.document, loaded.hasSameInputs(as: document) {
                updated.stale = false
            } else if updated.draft?.hasManualEdits == true {
                updated.stale = true
            } else {
                updated = ConflictEditorState(document: loaded, draft: loaded.text.flatMap { $0.hunks.isEmpty ? nil : MergeDraft($0) })
                activeHunk = nil
            }
            state = updated
        } catch {
            guard !Task.isCancelled else { return }
            if state.draft?.hasManualEdits == true {
                state.stale = true
            } else {
                state.document = nil
                state.draft = nil
            }
            state.failure = error.localizedDescription
        }
    }

    private var toolbar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: zoom(12)) {
                fileHeading
                Spacer(minLength: 0)
                actions
            }
            VStack(alignment: .leading, spacing: zoom(8)) {
                fileHeading
                ViewThatFits(in: .horizontal) {
                    actions
                    VStack(alignment: .leading, spacing: zoom(6)) {
                        fileActions
                        editorActions
                    }
                    VStack(alignment: .leading, spacing: zoom(6)) {
                        fileActions
                        layoutPicker
                        HStack(spacing: zoom(7)) {
                            advanceButton
                            stageButton
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, zoom(12)).padding(.vertical, zoom(8))
        .background(theme.workspace.sidebar)
        .overlay(alignment: .bottom) { theme.workspace.divider.frame(height: 1) }
    }

    private var fileHeading: some View {
        HStack(spacing: zoom(8)) {
            if !embedded {
                Button(action: close) { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Back to changed files")
            }
            Image(systemName: "doc.text").foregroundStyle(theme.workspace.accent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: zoom(3)) {
                Text((request.path as NSString).lastPathComponent)
                    .font(.system(size: zoom(13), weight: .semibold))
                let directory = (request.path as NSString).deletingLastPathComponent
                if !directory.isEmpty {
                    Text(directory).font(.system(size: zoom(10.5), design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1).truncationMode(.middle).help(request.path)
        }
    }

    private var actions: some View {
        HStack(spacing: zoom(7)) {
            fileActions
            editorActions
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var fileActions: some View {
        HStack(spacing: zoom(6)) {
            Button(zoomed: "Accept All Current") { chooseAll(.left) }
            Button(zoomed: "Accept All Incoming") { chooseAll(.right) }
        }
        .controlSize(.small)
        .disabled(busy || state.stale || state.document == nil)
    }

    private var editorActions: some View {
        HStack(spacing: zoom(7)) {
            advanceButton
            layoutPicker
            stageButton
        }
    }

    private var advanceButton: some View {
        Button(zoomed: "Next Conflict") { nextConflict() }
            .controlSize(.small)
            .disabled(busy || nextHunk == nil && advanceFile == nil)
    }

    private var stageButton: some View {
        let staging = activity == .resolve(request.path, workingCopy: false)
        return Button(zoomed: "Save and Stage", progress: staging ? "Staging…" : nil) { stage() }
            .buttonStyle(.borderedProminent)
            .tint(theme.workspace.commitButton)
            .controlSize(.small)
            .disabled(!canSave)
    }

    @ViewBuilder
    private var layoutPicker: some View {
        if let text = state.document?.text, !text.hunks.isEmpty {
            Picker("Conflict layout", selection: $layout) {
                ForEach(Layout.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize().controlSize(.small)
        }
    }

    private var nextHunk: Int? {
        guard let hunks = state.document?.text?.hunks, let first = hunks.first, let draft = state.draft else { return nil }
        let unresolved = hunks.map(\.id).filter { draft.choices[$0] == nil }
        let current = activeHunk ?? first.id
        return unresolved.first(where: { $0 > current }) ?? unresolved.first(where: { $0 < current })
    }

    private func nextConflict() {
        if let nextHunk {
            layout = .hunks
            activeHunk = nextHunk
        } else {
            advanceFile?()
        }
    }

    private func chooseAll(_ choice: ConflictChoice) {
        guard let document = state.document, !busy, !state.stale else { return }
        if let hunkList = document.text?.hunks, !hunkList.isEmpty, var draft = state.draft {
            var updated = state
            for hunk in hunkList {
                draft.choose(choice, for: hunk, replacing: true)
            }
            updated.selectedLines.removeAll()
            updated.draft = draft
            state = updated
        } else {
            chooseFile(choice)
        }
    }

    private func stage() {
        guard canSave, let document = state.document else { return }
        if let draft = state.draft {
            if draft.hasManualEdits { save(document, .edited(Data(draft.string.utf8), side: state.fileChoice)) }
            else if let choice = state.fileChoice { save(document, .side(choice)) }
            else { save(document, .hunks(draft.choices)) }
        } else if let choice = state.fileChoice {
            save(document, .side(choice))
        }
    }

    @ViewBuilder
    private func textContent(document: GitConflict, text: ConflictText) -> some View {
        switch layout {
        case .hunks: conflictPanes(text)
        case .split:
            HStack(spacing: 0) {
                ConflictVersionPane(title: currentTitle, side: document.left, root: request.root, path: request.path)
                theme.workspace.divider.frame(width: 1)
                ConflictVersionPane(title: incomingTitle, side: document.right, root: request.root, path: request.path)
            }
        case .merged: editor
        }
    }

    private var currentTitle: String {
        integration.gitCommand == "rebase" ? "Current · Rebased base" : "Current · " + branch
    }

    private var incomingTitle: String {
        if integration.gitCommand == "rebase" { return "Incoming · Commit being replayed" }
        return integration == .revert ? "Incoming · Reverted changes" : "Incoming changes"
    }

    private func conflictPanes(_ text: ConflictText) -> some View {
        GeometryReader { geometry in
            let dividerHeight = zoom(6)
            let height = max(0, geometry.size.height - dividerHeight)
            let minimum = min(zoom(100), height / 2)
            let topHeight = min(height - minimum, max(minimum, height * hunkPaneFraction))
            VStack(spacing: 0) {
                ScrollViewReader { scroll in
                    WorkspaceScrollView {
                        LazyVStack(alignment: .leading, spacing: zoom(10)) {
                            ForEach(text.hunks) { hunk in
                                hunkCard(hunk).id(hunk.id)
                            }
                        }
                        .padding(zoom(11))
                    }
                    .onChange(of: activeHunk, initial: true) { _, id in
                        guard let id else { return }
                        withAnimation(WorkspaceMotion.panel(reduceMotion: reduceMotion)) { scroll.scrollTo(id, anchor: .top) }
                    }
                }
                .frame(height: topHeight)
                Divider()
                    .frame(height: dividerHeight)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("conflictPanes"))
                        .onChanged { drag in
                            guard height > 0 else { return }
                            let y = drag.location.y - dividerHeight / 2
                            hunkPaneFraction = min(height - minimum, max(minimum, y)) / height
                        })
                    .accessibilityLabel("Resize conflict panes")
                    .accessibilityAdjustableAction { direction in
                        hunkPaneFraction = min(1, max(0, hunkPaneFraction + (direction == .increment ? 0.1 : -0.1)))
                    }
                editor
            }
            .coordinateSpace(name: "conflictPanes")
        }
    }

    private func hunkCard(_ hunk: ConflictHunk) -> some View {
        let resolved = state.draft?.choices[hunk.id] != nil
        let lines = state.selectedLines[hunk.id] ?? ConflictSelectedLines(hunk: hunk, choice: state.draft?.choices[hunk.id])
        return VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    hunkHeading(hunk, resolved: resolved)
                    Spacer(minLength: 0)
                    hunkActions(hunk)
                }
                VStack(alignment: .leading, spacing: zoom(6)) {
                    hunkHeading(hunk, resolved: resolved)
                    hunkActions(hunk)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(zoom(8))
            .background(theme.workspace.panel)
            VStack(alignment: .leading, spacing: 1) {
                ConflictLines(title: currentTitle, content: hunk.left, startLine: hunk.line, path: request.path,
                              tint: theme.workspace.accent, selected: lines.current,
                              selectLine: { selectLine($0, current: true, in: hunk) })
                ConflictLines(title: incomingTitle, content: hunk.right, startLine: hunk.line, path: request.path,
                              tint: theme.patch.addition, selected: lines.incoming,
                              selectLine: { selectLine($0, current: false, in: hunk) })
            }
            .disabled(busy || state.stale)
        }
        .background(theme.workspace.sidebar)
        .clipShape(RoundedRectangle(cornerRadius: zoom(8)))
        .overlay {
            RoundedRectangle(cornerRadius: zoom(8))
                .strokeBorder(activeHunk == hunk.id ? theme.workspace.accent.opacity(0.65) : theme.workspace.divider)
                .allowsHitTesting(false)
        }
    }

    private func hunkHeading(_ hunk: ConflictHunk, resolved: Bool) -> some View {
        HStack(spacing: zoom(6)) {
            Image(systemName: resolved ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(resolved ? theme.patch.addition : theme.pull.amber)
                .accessibilityLabel(resolved ? "Resolved" : "Unresolved")
            Text("Conflict \(hunk.id + 1)").font(.system(size: zoom(12), weight: .semibold))
            let lines = max(ConflictLines.count(hunk.left), ConflictLines.count(hunk.right), 1)
            Text(lines == 1 ? "Line \(hunk.line)" : "Lines \(hunk.line)–\(hunk.line + lines - 1)")
                .font(.system(size: zoom(10.5), weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func hunkActions(_ hunk: ConflictHunk) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: zoom(5)) {
                versionChoices(hunk)
                otherHunkChoices(hunk)
            }
            VStack(alignment: .leading, spacing: zoom(5)) {
                HStack(spacing: zoom(5)) { versionChoices(hunk) }
                HStack(spacing: zoom(5)) { otherHunkChoices(hunk) }
            }
        }
        .controlSize(.small)
        .disabled(busy || state.stale)
    }

    @ViewBuilder
    private func versionChoices(_ hunk: ConflictHunk) -> some View {
        hunkChoice(.left, title: "Current", hunk: hunk)
        hunkChoice(.right, title: "Incoming", hunk: hunk)
    }

    @ViewBuilder
    private func otherHunkChoices(_ hunk: ConflictHunk) -> some View {
        hunkChoice(.both, title: "Both", hunk: hunk)
        Button(zoomed: "Edit") { beginEditing(hunk) }
            .accessibilityLabel("Edit conflict \(hunk.id + 1)")
            .help("Start editing this conflict in the merged result")
    }

    private func hunkChoice(_ choice: ConflictChoice, title: String, hunk: ConflictHunk) -> some View {
        let selected = state.selectedLines[hunk.id] == nil && state.draft?.choices[hunk.id] == choice
        return Button {
            select(choice, hunk: hunk)
        } label: {
            HStack(spacing: zoom(3)) {
                if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
                Text(title)
            }
            .font(.system(size: zoom(11), weight: .medium))
        }
        .accessibilityLabel("Conflict \(hunk.id + 1), \(title)")
        .accessibilityIdentifier("Conflict \(hunk.id + 1), \(choice.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(choice == .both ? "Keep current lines followed by incoming lines" : "Keep " + title.lowercased() + " lines")
    }

    private func select(_ choice: ConflictChoice, hunk: ConflictHunk) {
        guard !busy, !state.stale else { return }
        var updated = state
        let custom = updated.selectedLines.removeValue(forKey: hunk.id) != nil
        updated.draft?.choose(choice, for: hunk, replacing: custom)
        state = updated
        activeHunk = hunk.id
    }

    private func selectLine(_ index: Int, current: Bool, in hunk: ConflictHunk) {
        guard !busy, !state.stale else { return }
        var updated = state
        guard var draft = updated.draft else { return }
        var selected = updated.selectedLines[hunk.id] ?? ConflictSelectedLines(hunk: hunk, choice: draft.choices[hunk.id])
        selected.toggle(index, inCurrent: current)
        draft.chooseLines(selected.result(for: hunk), for: hunk)
        updated.draft = draft
        updated.selectedLines[hunk.id] = selected
        state = updated
        activeHunk = hunk.id
    }

    private func beginEditing(_ hunk: ConflictHunk) {
        guard !busy, !state.stale else { return }
        guard let draft = state.draft else { return }
        if draft.choices[hunk.id] == nil { select(.both, hunk: hunk) }
        else { state.draft?.reveal(hunk) }
        focusEditor = UUID()
    }

    @ViewBuilder
    private var editor: some View {
        if let current = state.draft {
            VStack(spacing: 0) {
                HStack {
                    Label("Live Merged Result", systemImage: "pencil.line")
                        .font(.system(size: zoom(12), weight: .semibold))
                    Spacer(minLength: 0)
                    Text(current.remaining == 0 ? "Ready to stage" : "\(current.remaining) unresolved")
                        .foregroundStyle(current.remaining == 0 ? theme.patch.addition : theme.pull.amber)
                        .font(.system(size: zoom(11), weight: .medium))
                }
                .padding(.horizontal, zoom(12)).padding(.vertical, zoom(7))
                .background(theme.workspace.panel)
                MergeEditor(draft: current, path: request.path, enabled: !busy, focusRequest: focusEditor) { state.draft = $0 }
            }
        }
    }

    private func chooseFile(_ choice: ConflictChoice) {
        guard state.fileChoice != choice else { return }
        state.draft = nil
        state.fileChoice = choice
    }

    private func wholeFile(_ document: GitConflict) -> some View {
        VStack(alignment: .leading, spacing: zoom(9)) {
            Text("Choose the version to stage").font(zoom.font(.headline))
            HStack {
                fileOption(.left, label: document.left == nil ? "Left · Delete file" : "Left · " + (integration.gitCommand == "rebase" ? "Rebased base" : branch))
                let oldTitle = integration.gitCommand == "rebase" ? "Commit being replayed" : integration == .revert ? "Reverted changes" : "Incoming changes"
                fileOption(.right, label: document.right == nil ? "Right · Delete file" : "Right · " + oldTitle)
            }
            .disabled(busy || state.stale)
            let staging = activity == .resolve(request.path, workingCopy: true)
            Button(zoomed: "Stage Current Working Copy", progress: staging ? "Staging…" : nil) { save(document, .workingCopy) }
                .disabled(busy || state.stale)
            WholeFileResult(document: document, choice: state.fileChoice, root: request.root,
                            loadText: { if state.draft == nil { state.draft = MergeDraft(file: $0) } })
                .id(state.fileChoice)
            if state.draft != nil { editor }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(zoom(13))
    }

    private func fileOption(_ choice: ConflictChoice, label: String) -> some View {
        Button { chooseFile(choice) } label: {
            Label(label, systemImage: state.fileChoice == choice ? "checkmark.circle.fill" : "circle")
        }
    }

    private var staleBanner: some View {
        HStack(spacing: zoom(8)) {
            Label("The file changed on disk. Copy your edits before reopening it.", systemImage: "exclamationmark.triangle")
                .foregroundStyle(theme.pull.amber)
            Spacer(minLength: 0)
            Button(zoomed: "Reload File…") { confirmsReload = true }
                .controlSize(.small)
                .disabled(busy)
        }
        .font(.system(size: zoom(11.5), weight: .medium))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(zoom(9))
    }
}

private struct ConflictLines: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let title: String
    let content: Data
    let startLine: Int
    let path: String
    let tint: Color
    var selected: Set<Int> = []
    var selectLine: ((Int) -> Void)? = nil

    private static func lines(_ data: Data) -> [Substring] {
        guard !data.isEmpty else { return [] }
        let text = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
        return (text.hasSuffix("\n") ? text.dropLast() : text[...]).split(separator: "\n", omittingEmptySubsequences: false)
    }

    nonisolated static func count(_ content: Data) -> Int {
        guard !content.isEmpty else { return 0 }
        let breaks = content.reduce(into: 0) { if $1 == 10 { $0 += 1 } }
        return breaks + (content.last == 10 ? 0 : 1)
    }

    var body: some View {
        let lines = Self.lines(content)
        let highlighting = CodeHighlighting(path: path, theme: theme)
        LazyVStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: zoom(11), weight: .semibold))
                .foregroundStyle(tint).lineLimit(1)
                .padding(.horizontal, zoom(9)).padding(.vertical, zoom(6))
            theme.workspace.divider.frame(height: 1)
            if lines.isEmpty {
                Text("No lines").font(zoom.font(.caption).italic()).foregroundStyle(.secondary).padding(zoom(9))
            }
            ForEach(lines.indices, id: \.self) { index in
                let number = startLine + index
                let text = String(lines[index])
                if let selectLine {
                    Button { selectLine(index) } label: { line(number, text: text, highlighting: highlighting) }
                        .buttonStyle(InspectorFileRowStyle(selected: selected.contains(index)))
                        .accessibilityLabel("\(title), line \(number): \(text)")
                        .accessibilityHint(selected.contains(index) ? "Remove this line from the merged result" : "Include this line in the merged result")
                        .accessibilityAddTraits(selected.contains(index) ? .isSelected : [])
                } else {
                    line(number, text: text, highlighting: highlighting).textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(theme.patch.editor)
    }

    private func line(_ number: Int, text: String, highlighting: CodeHighlighting) -> some View {
        HStack(alignment: .top, spacing: zoom(6)) {
            Text(number.formatted(.number.grouping(.never)))
                .foregroundStyle(.secondary)
                .frame(width: zoom(31), alignment: .trailing)
                .accessibilityHidden(true)
            Text(highlighting.highlight(text))
                .foregroundStyle(theme.patch.code)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: zoom(11.5), design: .monospaced))
        .padding(.trailing, zoom(7)).padding(.vertical, zoom(2))
        .frame(minHeight: zoom(19))
        .contentShape(Rectangle())
    }
}

private struct ConflictVersionPane: View {
    let title: String
    let side: GitConflict.Side?
    let root: URL
    let path: String
    @Environment(\.appTheme) private var theme
    @State private var bytes: Data?
    @State private var message: String?

    var body: some View {
        Group {
            if let bytes {
                WorkspaceScrollView {
                    ConflictLines(title: title, content: bytes, startLine: 1, path: path, tint: theme.workspace.accent)
                }
            } else if let message {
                ContentUnavailableView(title, systemImage: "doc", description: Text(message))
            } else {
                ProgressView("Reading \(title.lowercased())…")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: side?.oid) {
            bytes = nil
            message = nil
            guard let side else {
                message = "The file is absent on this side."
                return
            }
            do {
                let data = try await GitRepository.git(["cat-file", "blob", side.oid], in: root, maximumOutputBytes: 512 * 1024)
                try Task.checkCancellation()
                if data.contains(0) || String(data: data, encoding: .utf8) == nil {
                    message = "Binary file"
                } else {
                    bytes = data
                }
            } catch RepositoryReadError.outputLimitExceeded {
                if !Task.isCancelled { message = "This file is too large to preview." }
            } catch {
                if !Task.isCancelled { message = error.localizedDescription }
            }
        }
    }
}
private struct WholeFileResult: View {
    let document: GitConflict
    let choice: ConflictChoice?
    let root: URL

    let loadText: (Data) -> Void
    @State private var loaded = false
    @State private var message: String?

    private var side: GitConflict.Side? { choice == .left ? document.left : document.right }

    var body: some View {
        Group {
            if choice == nil {
                Text("Choose a side to preview the result.").foregroundStyle(.secondary)
            } else if side == nil {
                Label("The file will be deleted.", systemImage: "trash")
            } else if let message {
                Text(message).foregroundStyle(.secondary)
            } else if loaded {
                EmptyView()
            } else {
                ProgressView("Reading file…")
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .task(id: side?.oid) {
            loaded = false
            message = nil
            guard choice != nil, let side else { return }
            do {
                let bytes = try await GitRepository.git(["cat-file", "blob", side.oid], in: root)
                guard !Task.isCancelled else { return }
                if bytes.contains(0) || String(data: bytes, encoding: .utf8) == nil {
                    message = "Binary file · \(ByteCountFormatter.string(fromByteCount: Int64(bytes.count), countStyle: .file))"
                } else {
                    if side.mode == "120000" {
                        message = "Symbolic link → " + String(decoding: bytes, as: UTF8.self)
                    } else {
                        loadText(bytes)
                        loaded = true
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                message = error.localizedDescription
            }
        }
    }
}
