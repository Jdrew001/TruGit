import SwiftUI

enum PreferenceKey {
    static let settingsSection = "settingsSection"
    static let launchAnimation = "showLaunchAnimation"
    static let commitAction = "commitButtonAction"
    static let workingTree = "workingChangesTree"
    static let workingDescending = "workingChangesDescending"
    static let historyTree = "commitInspectorTree"
    static let historyDescending = "commitInspectorDescending"
    static let diffLayout = "diffLayout"
    static let diffWrapLines = "diffWrapLines"
}

enum SettingsSection: String, CaseIterable {
    case appearance = "Themes & Avatars"
    case general = "General"
    case git = "Git & Commits"
    case accounts = "Accounts"
    case shortcuts = "Shortcuts"

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .git: "circlebadge"
        case .accounts: "globe"
        case .appearance: "sparkles"
        case .shortcuts: "command"
        }
    }
}

@MainActor @Observable
final class SettingsPresentation {
    private(set) var isPresented = false
    var section: SettingsSection {
        didSet { UserDefaults.standard.set(section.rawValue, forKey: PreferenceKey.settingsSection) }
    }

    init() {
        let saved = UserDefaults.standard.string(forKey: PreferenceKey.settingsSection)
        switch saved {
        case nil, "Avatars", "Appearance": section = .appearance
        case "GitHub": section = .accounts
        default: section = SettingsSection(rawValue: saved ?? "") ?? .general
        }
        if let saved, saved != section.rawValue {
            UserDefaults.standard.set(section.rawValue, forKey: PreferenceKey.settingsSection)
        }
    }

    func open(_ destination: SettingsSection? = nil) {
        if let destination { section = destination }
        isPresented = true
    }

    func close() { isPresented = false }
}

struct SettingsOverlay: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let settings: SettingsPresentation
    @Binding var theme: AppTheme
    let repositoryRoot: URL?
    let onDone: () -> Void

    func body(content: Content) -> some View {
        content
            .disabled(settings.isPresented)
            .allowsHitTesting(!settings.isPresented)
            .accessibilityHidden(settings.isPresented)
            .blur(radius: settings.isPresented && !reduceTransparency ? 2 : 0)
            .overlay {
                if settings.isPresented {
                    ZStack {
                        Color.black.opacity(0.55)
                            .onTapGesture(perform: settings.close)
                            .accessibilityHidden(true)
                        TruGitSettings(selectedTheme: $theme, repositoryRoot: repositoryRoot, onDone: onDone)
                            .padding(16)
                            .appZoomTypography()
                    }
                    .ignoresSafeArea()
                    .transition(.opacity)
                }
            }
            .animation(WorkspaceMotion.panel(reduceMotion: reduceMotion), value: settings.isPresented)
    }
}

private struct TruGitSettings: View {
    @Environment(SettingsPresentation.self) private var settings
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Binding var selectedTheme: AppTheme
    let repositoryRoot: URL?
    let onDone: () -> Void
    @State private var hovered: SettingsSection?
    @FocusState private var focused: Bool
    @Namespace private var selection

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: zoom(16))
        VStack(spacing: 0) {
            VStack(spacing: zoom(10)) {
                titleBar
                tabs
            }
            .padding(.horizontal, zoom(16))
            .padding(.top, zoom(12))
            .padding(.bottom, zoom(10))
            .background(theme.workspace.primary.opacity(0.025))
            SettingsDivider()
            ScrollView {
                VStack(alignment: .leading, spacing: zoom(16)) {
                    switch settings.section {
                    case .general:
                        FileListSettings()
                        UpdateSettings()
                    case .git:
                        CommitSettings(repositoryRoot: repositoryRoot)
                    case .accounts:
                        GitHubAccountView(inSettings: true)
                        PullRequestSettings()
                    case .appearance:
                        AppearanceSettings(theme: $selectedTheme)
                    case .shortcuts:
                        ShortcutSettings()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(zoom(20))
            }
            .id(settings.section)
            .scrollBounceBehavior(.basedOnSize)
            SettingsDivider()
            footer
        }
        .font(.system(size: zoom(12.5)))
        .foregroundStyle(theme.workspace.primary)
        .frame(maxWidth: zoom(760), maxHeight: zoom(580))
        .background(reduceTransparency ? theme.workspace.panel : theme.workspace.elevated)
        .clipShape(shape)
        .overlay { shape.strokeBorder(theme.workspace.primary.opacity(0.14)).allowsHitTesting(false) }
        .shadow(color: .black.opacity(0.65), radius: zoom(45), y: zoom(28))
        .contentShape(shape)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings-panel")
        .accessibilityAddTraits(.isModal)
    }

    private var titleBar: some View {
        ZStack {
            Text("TruGit Settings").font(.system(size: zoom(12.5), weight: .semibold))
            HStack(spacing: zoom(8)) {
                Button(action: settings.close) {
                    trafficLight(Color(red: 1, green: 95/255, blue: 87/255))
                        .padding(zoom(6)).contentShape(Rectangle())
                }
                .padding(-zoom(6))
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close Settings")
                .help("Close Settings")
                trafficLight(Color(red: 254/255, green: 188/255, blue: 46/255)).accessibilityHidden(true)
                trafficLight(Color(red: 40/255, green: 200/255, blue: 64/255)).accessibilityHidden(true)
                Spacer()
                SettingsKeycap(keys: "⌘,", compact: true)
            }
        }
        .frame(height: zoom(19))
    }

    private func trafficLight(_ color: Color) -> some View {
        Circle().fill(color)
            .frame(width: zoom(12), height: zoom(12))
            .overlay { Circle().stroke(.black.opacity(0.3), lineWidth: 1) }
    }

    private var tabs: some View {
        HStack(spacing: zoom(6)) {
            ForEach(SettingsSection.allCases, id: \.self) { item in
                let active = settings.section == item
                let shape = RoundedRectangle(cornerRadius: zoom(12))
                Button { settings.section = item } label: {
                    VStack(spacing: zoom(4)) {
                        Image(systemName: item.icon)
                            .font(.system(size: zoom(16)))
                            .background {
                                if item == .git {
                                    HStack(spacing: zoom(10)) {
                                        Rectangle()
                                        Rectangle()
                                    }.frame(width: zoom(17), height: zoom(1.5))
                                }
                            }
                            .frame(height: zoom(16))
                            .foregroundStyle(active ? theme.workspace.accentText : theme.workspace.secondary)
                        Text(item.rawValue)
                            .font(.system(size: zoom(11), weight: .medium))
                            .frame(minHeight: zoom(16.5))
                            .foregroundStyle(active || hovered == item ? theme.workspace.primary : theme.workspace.secondary)
                    }
                    .padding(.horizontal, zoom(14)).padding(.vertical, zoom(6))
                    .background {
                        if active {
                            shape.fill(theme.workspace.segmentActive)
                                .overlay { shape.strokeBorder(theme.workspace.divider) }
                                .matchedGeometryEffect(id: "selectedTab", in: selection)
                        } else if hovered == item {
                            shape.fill(theme.workspace.subtle)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { hovered = item } else if hovered == item { hovered = nil }
                }
                .accessibilityLabel(item.rawValue)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: settings.section)
    }

    private var footer: some View {
        HStack {
            Text("Preferences are saved automatically on this Mac.")
                .font(.system(size: zoom(11))).foregroundStyle(theme.workspace.secondary)
            Spacer()
            Button {
                settings.close()
                onDone()
            } label: {
                Text("Done").font(.system(size: zoom(12), weight: .medium))
                    .padding(.horizontal, zoom(14)).padding(.vertical, zoom(5))
                    .foregroundStyle(theme.workspace.commitButtonLabel)
                    .background(theme.workspace.accent, in: Capsule())
                    .contentShape(Capsule())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, zoom(16)).padding(.vertical, zoom(10))
        .background(theme.workspace.primary.opacity(0.02))
    }
}

struct SettingsDivider: View {
    @Environment(\.appTheme) private var theme
    var body: some View { theme.workspace.divider.frame(height: 1) }
}

struct SettingsGroup<Content: View>: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: zoom(12))
        VStack(alignment: .leading, spacing: zoom(6)) {
            Text(title).textCase(.uppercase).tracking(zoom(0.63))
                .font(.system(size: zoom(10.5), weight: .semibold))
                .frame(minHeight: zoom(16))
                .foregroundStyle(theme.workspace.secondary)
                .padding(.horizontal, zoom(4))
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.workspace.card, in: shape)
                .overlay { shape.strokeBorder(theme.workspace.divider).allowsHitTesting(false) }
        }
    }
}

struct SettingsRow<Control: View>: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let title: String
    var detail: String? = nil
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(spacing: zoom(12)) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).frame(minHeight: zoom(19))
                if let detail {
                    Text(detail).font(.system(size: zoom(11))).foregroundStyle(theme.workspace.secondary)
                        .frame(minHeight: zoom(16.5))
                }
            }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            control().fixedSize()
        }
        .padding(.horizontal, zoom(14))
        .padding(.vertical, zoom(10))
    }
}

struct SettingsSwitch: View {
    let title: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(title: title, detail: detail) {
            Toggle(title, isOn: $isOn)
                .labelsHidden().accessibilityLabel(title)
                .toggleStyle(SettingsSwitchStyle())
        }
    }
}

private struct SettingsSwitchStyle: ToggleStyle {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Circle().fill(.white)
                .frame(width: zoom(20), height: zoom(20))
                .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
                .frame(width: zoom(36), alignment: configuration.isOn ? .trailing : .leading)
                .padding(zoom(2))
                .background(configuration.isOn ? Color(red: 48/255, green: 209/255, blue: 88/255)
                            : theme.workspace.primary.opacity(0.18), in: Capsule())
                .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: configuration.isOn)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

private struct SettingsSegments<Selection: Hashable>: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let label: String
    @Binding var selection: Selection
    let choices: [(String, Selection)]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: zoom(7))
        HStack(spacing: 0) {
            ForEach(choices, id: \.1) { name, value in
                let selected = selection == value
                Button { selection = value } label: {
                    Text(name)
                        .font(.system(size: zoom(11.5)))
                        .foregroundStyle(selected ? theme.workspace.primary : theme.workspace.secondary)
                        .padding(.horizontal, zoom(12)).padding(.vertical, zoom(3))
                        .background(selected ? theme.workspace.segmentActive : .clear,
                                    in: RoundedRectangle(cornerRadius: zoom(5)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(zoom(2))
        .background(theme.workspace.input, in: shape)
        .overlay { shape.strokeBorder(theme.workspace.divider).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

struct SettingsSecondaryButtonStyle: ButtonStyle {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: zoom(11.5)))
            .foregroundStyle(theme.workspace.primary)
            .padding(.horizontal, zoom(10))
            .frame(minHeight: zoom(25))
            .background(theme.workspace.primary.opacity(configuration.isPressed ? 0.14 : 0.06),
                        in: RoundedRectangle(cornerRadius: zoom(8)))
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.45)
    }
}

private struct SettingsKeycap: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let keys: String
    var compact = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: zoom(4))
        Text(keys).font(.system(size: zoom(compact ? 10 : 11), design: .monospaced))
            .foregroundStyle(theme.workspace.secondary)
            .padding(.horizontal, zoom(compact ? 6 : 8))
            .frame(minHeight: zoom(compact ? 19 : 22.5))
            .background(theme.workspace.primary.opacity(0.06), in: shape)
            .overlay { if !compact { shape.strokeBorder(theme.workspace.divider) } }
    }
}

private struct FileListSettings: View {
    @AppStorage(PreferenceKey.workingTree) private var workingTree = true
    @AppStorage(PreferenceKey.workingDescending) private var workingDescending = false
    @AppStorage(PreferenceKey.historyTree) private var historyTree = false
    @AppStorage(PreferenceKey.historyDescending) private var historyDescending = false

    var body: some View {
        SettingsGroup(title: "File Lists") {
            listOptions("Uncommitted Changes", tree: $workingTree, descending: $workingDescending)
            SettingsDivider()
            listOptions("Commit History", tree: $historyTree, descending: $historyDescending)
        }
    }

    private func listOptions(_ name: String, tree: Binding<Bool>, descending: Binding<Bool>) -> some View {
        SettingsRow(title: name, detail: "File layout and sort order") {
            HStack {
                SettingsSegments(label: "Layout for " + name, selection: tree, choices: [("Path", false), ("Tree", true)])
                SettingsSegments(label: "Sort order for " + name, selection: descending, choices: [("A–Z", false), ("Z–A", true)])
            }
        }
    }
}

struct GitAuthor {
    let name: String
    let email: String

    static func read(in root: URL) async -> Self? {
        guard let data = try? await GitRepository.git(["var", "GIT_AUTHOR_IDENT"], in: root) else { return nil }
        let identity = String(decoding: data, as: UTF8.self)
        guard let opening = identity.lastIndex(of: "<"),
              let closing = identity[opening...].firstIndex(of: ">") else { return nil }
        let name = identity[..<opening].trimmingCharacters(in: .whitespacesAndNewlines)
        let email = String(identity[identity.index(after: opening)..<closing])
        return Self(name: name, email: email)
    }
}

private struct CommitSettings: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let repositoryRoot: URL?
    @State private var author: GitAuthor?
    @AppStorage(PreferenceKey.commitAction) private var action = CommitButtonAction.commitAndPush

    var body: some View {
        if let author {
            SettingsGroup(title: "Author Identity") {
                identityRow("Full Name", value: author.name)
                SettingsDivider()
                identityRow("Email Address", value: author.email, monospaced: true)
            }
        }
        SettingsGroup(title: "Commit Behavior") {
            SettingsRow(title: "Commit Button Action", detail: "Default action for staged changes") {
                Menu {
                    Picker("Commit button action", selection: $action) {
                        ForEach(CommitButtonAction.allCases, id: \.self) { action in
                            Text(action.title(amending: false)).tag(action)
                        }
                    }
                } label: {
                    HStack(spacing: zoom(12)) {
                        Text(action.title(amending: false))
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: zoom(10)))
                    }
                    .font(.system(size: zoom(12)))
                    .padding(.horizontal, zoom(10)).padding(.vertical, zoom(5))
                    .background(theme.workspace.input, in: RoundedRectangle(cornerRadius: zoom(8)))
                    .overlay { RoundedRectangle(cornerRadius: zoom(8)).strokeBorder(theme.workspace.divider) }
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                .accessibilityLabel("Commit button action")
                .accessibilityValue(action.title(amending: false))
            }
        }
        .task(id: repositoryRoot) {
            author = nil
            guard let repositoryRoot else { return }
            let identity = await GitAuthor.read(in: repositoryRoot)
            if !Task.isCancelled { author = identity }
        }
    }

    private func identityRow(_ label: String, value: String, monospaced: Bool = false) -> some View {
        SettingsRow(title: label) {
            Text(value)
                .font(.system(size: zoom(12), design: monospaced ? .monospaced : .default))
                .textSelection(.enabled)
                .frame(width: zoom(220), alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, zoom(10)).padding(.vertical, zoom(6))
                .background(theme.workspace.input, in: RoundedRectangle(cornerRadius: zoom(8)))
                .overlay { RoundedRectangle(cornerRadius: zoom(8)).strokeBorder(theme.workspace.divider) }
        }
    }
}

private struct PullRequestSettings: View {
    @Environment(PullMonitor.self) private var monitor
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme

    var body: some View {
        @Bindable var monitor = monitor
        SettingsGroup(title: "Pull Requests") {
            SettingsSwitch(title: "Show open count on the Pull Requests button", isOn: $monitor.showBadge)
            SettingsDivider()
            SettingsSwitch(title: "Notify me when a pull request is assigned to me", isOn: $monitor.notifyAssignments)
            SettingsDivider()
            SettingsSwitch(title: "Notify me when someone requests my review", isOn: $monitor.notifyReviews)
        }
        VStack(alignment: .leading, spacing: zoom(4)) {
            Text("TruGit checks open repositories every two minutes while running. Only direct assignments and review requests trigger notifications.")
                .foregroundStyle(theme.workspace.secondary)
            if monitor.permissionDenied && (monitor.notifyAssignments || monitor.notifyReviews) {
                Text("To receive alerts, allow TruGit in System Settings → Notifications.")
                    .foregroundStyle(theme.pull.amber)
            }
            if let error = monitor.error { Text(error).foregroundStyle(theme.pull.amber) }
        }
        .font(.system(size: zoom(11))).padding(.horizontal, zoom(4))
    }
}

private struct AppearanceSettings: View {
    @Binding var theme: AppTheme
    @AppStorage(PreferenceKey.launchAnimation) private var launchAnimation = true
    @AppStorage(PreferenceKey.diffLayout) private var diffLayout: DiffLayout = .split
    @AppStorage(PreferenceKey.diffWrapLines) private var wrapsLines = true

    var body: some View {
        ThemePreviews(selection: $theme)
        AvatarPicker().padding(.top, 8)
        SettingsGroup(title: "Code Diff") {
            SettingsRow(title: "Default Diff Layout") {
                SettingsSegments(label: "Default diff layout", selection: $diffLayout,
                                 choices: [("Split", .split), ("Unified", .unified)])
            }
            SettingsDivider()
            SettingsSwitch(title: "Wrap Long Lines", isOn: $wrapsLines)
        }
        SettingsGroup(title: "Window") {
            SettingsSwitch(title: "Play the Launch Animation", isOn: $launchAnimation)
        }
    }
}

private struct ThemePreviews: View {
    @Environment(\.appZoomLevel) private var zoom
    @Binding var selection: AppTheme
    @State private var hovered: AppTheme?

    var body: some View {
        VStack(spacing: zoom(8)) {
            HStack {
                Text("Window & Graph Themes (\(AppTheme.allCases.count))")
                    .textCase(.uppercase).tracking(zoom(0.65))
                    .font(.system(size: zoom(11), weight: .semibold))
                    .foregroundStyle(selection.workspace.muted)
                Spacer()
                Text(selection.title).font(.system(size: zoom(11.5), weight: .medium))
                    .foregroundStyle(selection.workspace.accentText)
            }.padding(.horizontal, zoom(4))
            let columns = [GridItem(.adaptive(minimum: zoom(118)), spacing: zoom(10))]
            LazyVGrid(columns: columns, spacing: zoom(10)) {
                ForEach(AppTheme.allCases, id: \.self) { theme in
                    let active = selection == theme
                    let shape = RoundedRectangle(cornerRadius: zoom(12))
                    Button { selection = theme } label: {
                        VStack(spacing: zoom(8)) {
                            VStack(alignment: .leading, spacing: zoom(12)) {
                                HStack(spacing: zoom(4)) {
                                    ForEach([Color.red, .yellow, .green], id: \.self) { color in
                                        Circle().fill(color).frame(width: zoom(6), height: zoom(6))
                                    }
                                }
                                HStack(spacing: zoom(4)) {
                                    Capsule().fill(theme.workspace.accent).frame(width: zoom(24), height: zoom(6))
                                    Capsule().fill(theme.patch.addition).frame(width: zoom(12), height: zoom(6))
                                }
                            }
                            .padding(zoom(6))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.workspace.panel, in: RoundedRectangle(cornerRadius: zoom(8)))
                            HStack(spacing: zoom(4)) {
                                Text(theme.title).lineLimit(1).font(.system(size: zoom(10.5), weight: .medium))
                                    .foregroundStyle(theme.workspace.primary)
                                Spacer(minLength: 0)
                                if active {
                                    Image(systemName: "checkmark").font(.system(size: zoom(11), weight: .semibold))
                                        .foregroundStyle(theme.workspace.accent)
                                }
                            }.frame(height: zoom(16))
                        }
                        .padding(zoom(9))
                        .background(theme.workspace.history, in: shape)
                        .overlay { shape.strokeBorder(active ? selection.workspace.accent : theme.workspace.divider) }
                        .background { if active { shape.stroke(selection.workspace.accent.opacity(0.4), lineWidth: zoom(4)) } }
                        .contentShape(shape)
                    }
                    .buttonStyle(.plain)
                    .scaleEffect(hovered == theme ? 1.02 : 1)
                    .onHover { inside in
                        if inside { hovered = theme } else if hovered == theme { hovered = nil }
                    }
                    .help(theme.title)
                    .accessibilityLabel(theme.title)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("color-theme-picker")
        }
    }
}

private struct AvatarPicker: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.avatarProfile) private var profile
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AvatarProfile.preference) private var assignments = Data()
    @State private var target = AvatarPerson.user
    @State private var hovered: AvatarIcon?
    @State private var confirmation: String?

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(12)) {
            VStack(alignment: .leading, spacing: zoom(8)) {
                Text("Non-Human Developer & AI Agent Avatars (\(AvatarIcon.allCases.count))")
                    .textCase(.uppercase).tracking(zoom(0.65))
                    .font(.system(size: zoom(11), weight: .semibold))
                    .foregroundStyle(theme.workspace.muted)
                    .accessibilityAddTraits(.isHeader)
                ViewThatFits(in: .horizontal) {
                    people.fixedSize()
                    ScrollView(.horizontal) { people }
                }
            }
            .padding(.horizontal, zoom(4))
            let columns = [GridItem(.adaptive(minimum: zoom(118)), spacing: zoom(10))]
            LazyVGrid(columns: columns, spacing: zoom(10)) {
                ForEach(AvatarIcon.allCases) { icon in
                    tile(icon)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if let confirmation {
                Text(confirmation).font(.system(size: zoom(11), weight: .medium))
                    .padding(.horizontal, zoom(10)).padding(.vertical, zoom(5))
                    .background(theme.workspace.panel, in: Capsule())
                    .allowsHitTesting(false)
            }
        }
        .task(id: confirmation) {
            guard confirmation != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { confirmation = nil }
        }
    }

    private var people: some View {
        HStack(spacing: zoom(6)) {
            ForEach(AvatarPerson.allCases, id: \.self) { person in
                let selected = target == person
                let icon = profile.icon(for: person)
                let title = label(person)
                Button { target = person } label: {
                    HStack(spacing: zoom(6)) {
                        AvatarBadge(icon: icon, size: 15)
                        Text(title).font(.system(size: zoom(11), weight: .medium)).lineLimit(1)
                    }
                    .padding(.horizontal, zoom(10)).padding(.vertical, zoom(4))
                    .foregroundStyle(selected ? Color.white : theme.workspace.secondary)
                    .background(selected ? theme.workspace.accent : theme.workspace.card, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityValue(icon.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func label(_ person: AvatarPerson) -> String {
        guard person == .user else { return person.rawValue }
        return profile.firstName == "You" ? "You" : "\(profile.firstName) (You)"
    }

    private func tile(_ icon: AvatarIcon) -> some View {
        let active = profile.icon(for: target) == icon
        let shape = RoundedRectangle(cornerRadius: zoom(12))
        return Button {
            var choices = profile.choices
            choices[target.rawValue] = icon.rawValue
            if let data = try? JSONEncoder().encode(choices) {
                assignments = data
                confirmation = "Assigned \(icon.name) to \(label(target))"
            }
        } label: {
            VStack(spacing: zoom(6)) {
                AvatarBadge(icon: icon, size: 40)
                VStack(spacing: 0) {
                    Text(icon.name).font(.system(size: zoom(11), weight: .medium)).frame(height: zoom(16.5))
                    Text(icon.category).font(.system(size: zoom(9.5))).foregroundStyle(theme.workspace.muted)
                        .frame(height: zoom(14))
                }.lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(zoom(11))
            .background(active ? theme.workspace.selection : theme.workspace.card, in: shape)
            .overlay { shape.strokeBorder(active ? theme.workspace.accent : theme.workspace.divider) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .scaleEffect(hovered == icon && !reduceMotion ? 1.02 : 1)
        .onHover { inside in
            if inside { hovered = icon } else if hovered == icon { hovered = nil }
        }
        .accessibilityLabel(icon.name)
        .accessibilityHint("Assign to \(label(target))")
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct ShortcutSettings: View {
    @Environment(\.appZoomLevel) private var zoom
    private let shortcuts = [
        ("Quick Open / Command Palette", "⌘ K"), ("Open TruGit Settings", "⌘ ,"),
        ("Toggle Source List Sidebar", "⌘ \\"), ("Filter References", "⌘ F"),
        ("Pull Current Branch", "⇧ ⌘ L"), ("Push Selected Branch", "⌘ P"),
        ("Commit Staged Changes", "⌘ ↩"), ("Switch Repository", "⌥ ⌘ P"),
        ("Changes", "⌘ 1"), ("Commits", "⌘ 2"), ("Pull Requests", "⌘ 3"),
        ("Add Repository", "⌘ O"), ("Refresh Repository", "⌘ R")
    ]

    var body: some View {
        SettingsGroup(title: "macOS Keyboard Shortcuts") {
            ForEach(shortcuts, id: \.0) { name, keys in
                if name != shortcuts.first?.0 { SettingsDivider() }
                HStack {
                    Text(name).fontWeight(.regular)
                    Spacer()
                    SettingsKeycap(keys: keys)
                }
                .padding(.horizontal, zoom(14)).padding(.vertical, zoom(8))
            }
        }
    }
}
