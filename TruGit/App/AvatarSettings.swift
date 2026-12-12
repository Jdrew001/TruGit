import SwiftUI

struct AvatarSettings: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(AvatarPreferences.self) private var avatars
    @State private var editing: AvatarTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(16)) {
            Text("Avatars").font(zoom.font(.title2).bold())
            HStack(spacing: zoom(12)) {
                if let preset = avatars.mine {
                    AvatarArtwork(preset: preset, size: 40)
                } else {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: zoom(32))).foregroundStyle(.secondary)
                        .frame(width: zoom(40), height: zoom(40))
                }
                VStack(alignment: .leading, spacing: zoom(4)) {
                    Text("My avatar").font(zoom.font(.headline))
                    if let preset = avatars.mine {
                        Text(preset.title).font(zoom.font(.callout))
                    }
                    Text(myIdentities).font(zoom.font(.caption)).foregroundStyle(.secondary)
                        .lineLimit(2).truncationMode(.tail)
                }
                Spacer()
                Button(zoomed: "Choose my avatar") { editing = .me }
            }
            .padding(zoom(14))
            .pullCard()

            VStack(alignment: .leading, spacing: zoom(9)) {
                Text("Other authors").font(zoom.font(.headline))
                if avatars.assignments.isEmpty {
                    Text("Right-click a commit or pull request to assign an avatar. Your choices are saved on this Mac.")
                        .font(zoom.font(.callout)).foregroundStyle(.secondary)
                }
                ForEach(avatars.assignments) { assignment in
                    HStack(spacing: zoom(10)) {
                        AvatarArtwork(preset: assignment.preset, size: 30)
                        VStack(alignment: .leading, spacing: zoom(3)) {
                            Text(assignment.author.name).font(zoom.font(.callout).weight(.medium))
                            if let detail = assignment.author.detail {
                                Text(detail).font(zoom.font(.caption)).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        Button(zoomed: "Change") { editing = .author(assignment.author) }
                            .accessibilityLabel("Change avatar for " + assignment.author.name)
                    }
                    Divider()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(zoom(14))
            .pullCard()
        }
        .workspaceSheet(item: $editing) { target in
            AvatarPicker(target: target, initial: avatars.preset(for: target))
                .appZoomTypography()
        }
    }

    private var myIdentities: String {
        let names = [avatars.gitAuthor?.name, avatars.githubAuthor.map { "@" + $0.name }].compactMap { $0 }
        return names.isEmpty ? "Uses your configured Git author and connected GitHub account." : names.joined(separator: " · ")
    }
}

struct AvatarPicker: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @Environment(AvatarPreferences.self) private var avatars
    let target: AvatarTarget
    @State private var selection: AvatarPreset?

    init(target: AvatarTarget, initial: AvatarPreset?) {
        self.target = target
        _selection = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(16)) {
            WorkspaceModalHeading(title: target.title)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: zoom(8)), count: 5), spacing: zoom(8)) {
                ForEach(AvatarPreset.allCases) { preset in
                    Button { selection = preset } label: {
                        VStack(spacing: zoom(6)) {
                            AvatarArtwork(preset: preset, size: 48)
                            Text(preset.title).font(zoom.font(.caption2)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, zoom(7))
                        .background(selection == preset ? theme.pull.blue.opacity(0.17) : theme.pull.rail,
                                    in: RoundedRectangle(cornerRadius: zoom(7)))
                        .overlay {
                            if selection == preset {
                                RoundedRectangle(cornerRadius: zoom(7)).strokeBorder(theme.pull.blue)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(preset.title)
                    .accessibilityAddTraits(selection == preset ? .isSelected : [])
                }
            }
            HStack {
                Button(zoomed: "Use default") { selection = nil }
                    .disabled(selection == nil)
                Spacer()
                Button(zoomed: "Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(zoomed: "Save avatar") {
                    avatars.save(selection, for: target)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(zoom(20))
        .frame(width: zoom(490))
        .background(theme.pull.canvas)
    }
}

struct AvatarArtwork: View {
    @Environment(\.appZoomLevel) private var zoom
    let preset: AvatarPreset
    let size: CGFloat

    var body: some View {
        Image(preset.assetName)
            .resizable().scaledToFill()
            .frame(width: zoom(size), height: zoom(size))
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}
