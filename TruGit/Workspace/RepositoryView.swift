import SwiftUI

struct RepositoryView: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(AvatarPreferences.self) private var avatars
    @Bindable var model: RepositoryModel
    @AppStorage(PreferenceKey.launchAnimation) private var launchAnimation = true
    @AppStorage("repositorySidebarExpanded") private var sidebarExpanded = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var repositoryReadyForFetch: URL? {
        guard scenePhase == .active, !model.isLaunching, !model.isLoading else { return nil }
        return model.activeTab?.root
    }

    var body: some View {
        @Bindable var avatars = avatars
        ZStack {
            if model.isLaunching && launchAnimation {
                LaunchSplash().transition(.opacity)
            } else {
                workspace.transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.workspace.history.ignoresSafeArea())
        .animation(launchAnimation ? .easeInOut(duration: reduceMotion ? 0.15 : 0.35) : nil, value: model.isLaunching)
        .overlay(alignment: .topTrailing) {
            if let success = model.success {
                Label {
                    Text(success.message).lineLimit(2)
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
                .font(zoom.font(.callout).weight(.medium))
                .padding(.horizontal, zoom(14))
                .padding(.vertical, zoom(10))
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: zoom(10)))
                .shadow(color: .black.opacity(0.15), radius: 5, y: 2)
                .padding(zoom(12))
                .allowsHitTesting(false)
                .task(id: success.id) {
                    AccessibilityNotification.Announcement(success.message).post()
                    do { try await Task.sleep(for: .seconds(4)) } catch { return }
                    if model.success?.id == success.id { model.success = nil }
                }
            }
        }
        .onAppear {
            let duration = reduceMotion ? Duration.milliseconds(800) : LaunchSplash.displayTime
            model.restoreSession(minimumDisplayTime: launchAnimation ? duration : .zero)
        }
        .task(id: model.activeTab?.root) { await model.observeActiveRepository() }
        .task(id: model.activeTab?.root) { await updateAvatarIdentity(for: model.activeTab?.root) }
        .sheet(item: $avatars.editing) { target in
            AvatarPicker(target: target, initial: avatars.preset(for: target))
                .appZoomTypography()
        }
        .onChange(of: repositoryReadyForFetch, initial: true) { _, repository in
            if repository != nil { model.fetchActiveRepositoryInBackground() }
        }
        .sheet(isPresented: $model.showingClone) { CloneRepositorySheet(model: model).appZoomTypography() }
        .sheet(item: $model.initialization) { review in
            InitializationSheet(review: review, cancel: { model.initialization = nil }) { selected in
                model.initializeRepositories(review, selected: selected)
            }
            .appZoomTypography()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let failure = model.failure, !model.isLaunching {
                VStack(spacing: 0) {
                    Divider()
                    let retry = failure.retry
                    let canRetry = retry.map { context in model.canRetry(in: context.root) } ?? false
                    GitErrorDetails(title: failure.title + (retry.map { " · " + $0.root.lastPathComponent + " / " + $0.branch.name } ?? ""),
                                    message: failure.message,
                                    retry: canRetry ? { model.retryFailure(failure.id) } : nil,
                                    retryDisabled: model.isLoading, retrying: model.retryingFailureID == failure.id,
                                    dismiss: { model.failure = nil })
                        .frame(maxWidth: zoom(850))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(zoom(8))
                }
                .background(theme.workspace.sidebar)
            }
        }
    }

    private func updateAvatarIdentity(for root: URL?) async {
        avatars.gitAuthor = nil
        guard let root else { return }
        let author = await AvatarIdentity.configuredGitAuthor(in: root)
        guard !Task.isCancelled else { return }
        avatars.gitAuthor = author
    }

    @ViewBuilder
    private var workspace: some View {
        if let tab = model.activeTab {
            VStack(spacing: 0) {
                RepositoryTabs(model: model, sidebarExpanded: sidebarExpanded) { sidebarExpanded.toggle() }
                RepositoryWorkspace(tab: tab, sidebarExpanded: sidebarExpanded,
                                    canChangeBranch: !model.isLoading, openWorktree: { model.switchWorktree(to: $0, in: tab) }, selectTab: model.selectTab,
                                    refresh: model.refresh, repoTabs: model.tabs, openRepository: model.openRepository) { action in
                    model.performBranchAction(action, in: tab)
                }
                .id(tab.root)
            }
        } else if model.isLoading || model.isLaunching {
            ProgressView("Reading repository…")
        } else {
            ContentUnavailableView {
                Label("Add a Git Repository", systemImage: "folder")
            } description: {
                Text("Choose an existing repository or initialize a folder with Git.")
            } actions: {
                Button(zoomed: "Add Repository…", action: model.openRepository)
                    .buttonStyle(.borderedProminent)
                Button(zoomed: "Clone Repository…", action: model.showCloneSheet)
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                AppZoomControls()
            }
        }
    }
}

private struct InitializationSheet: View {
    @Environment(\.appZoomLevel) private var zoom
    let review: RepositoryModel.InitializationReview
    let cancel: () -> Void
    let initialize: (Set<URL>) -> Void
    @State private var selected: Set<URL>

    init(review: RepositoryModel.InitializationReview, cancel: @escaping () -> Void, initialize: @escaping (Set<URL>) -> Void) {
        self.review = review
        self.cancel = cancel
        self.initialize = initialize
        _selected = State(initialValue: Set(review.folders.map(\.folder)))
    }

    var body: some View {
        let multiple = review.folders.count > 1
        VStack(alignment: .leading, spacing: zoom(14)) {
            Text(multiple ? "Initialize Git Repositories?" : "Initialize Git Repository?").font(zoom.font(.headline))
            Text(multiple ? "Choose which folders to initialize and open in tabs." : "TruGit will initialize this folder and open it in a tab.")
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: zoom(12)) {
                    ForEach(review.folders) { request in
                        if multiple {
                            Toggle(isOn: Binding(
                                get: { selected.contains(request.folder) },
                                set: { include in
                                    if include { selected.insert(request.folder) }
                                    else { selected.remove(request.folder) }
                                }
                            )) { folderLabel(request) }
                            .toggleStyle(.checkbox)
                        } else {
                            folderLabel(request)
                        }
                    }
                    if !review.openErrors.isEmpty {
                        Divider()
                        GitErrorDetails(title: "Couldn’t open these folders", message: review.openErrors.joined(separator: "\n\n"))
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: zoom(min(300, CGFloat(review.folders.count) * 46 + (review.openErrors.isEmpty ? 0 : 90))))
            HStack {
                Spacer()
                Button(zoomed: "Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button(zoomed: selected.count > 1 ? "Initialize \(selected.count) Repositories" : "Initialize Repository") {
                    initialize(selected)
                }.keyboardShortcut(.defaultAction).disabled(selected.isEmpty)
            }
        }.padding(zoom(20)).frame(width: zoom(480))
    }

    private func folderLabel(_ request: GitRepository.Initialization) -> some View {
        VStack(alignment: .leading, spacing: zoom(3)) {
            Text(request.folder.path).font(zoom.font(.callout).monospaced())
            if let parent = request.enclosingRepository {
                Text("Creates a separate repository inside " + parent.path + ".").font(zoom.font(.caption)).foregroundStyle(.secondary)
            }
        }
    }
}
