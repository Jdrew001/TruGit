import SwiftUI

struct AvatarSettings: View {
    @Environment(AvatarPreferences.self) private var avatars
    @State private var editing: AvatarTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Avatars").font(.title2.bold())
            HStack(spacing: 12) {
                if let preset = avatars.mine {
                    AvatarArtwork(preset: preset, size: 40)
                } else {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 32)).foregroundStyle(.secondary)
                        .frame(width: 40, height: 40)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("My avatar").font(.headline)
                    if let preset = avatars.mine {
                        Text(preset.title).font(.callout)
                    }
                    Text(myIdentities).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(2).truncationMode(.tail)
                }
                Spacer()
                Button("Choose my avatar") { editing = .me }
            }
            .padding(14)
            .pullCard()

            VStack(alignment: .leading, spacing: 9) {
                Text("Other authors").font(.headline)
                if avatars.assignments.isEmpty {
                    Text("Right-click a commit or pull request to assign an avatar. Your choices are saved on this Mac.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                ForEach(avatars.assignments) { assignment in
                    HStack(spacing: 10) {
                        AvatarArtwork(preset: assignment.preset, size: 30)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(assignment.author.name).font(.callout.weight(.medium))
                            if let detail = assignment.author.detail {
                                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        Button("Change") { editing = .author(assignment.author) }
                            .accessibilityLabel("Change avatar for " + assignment.author.name)
                    }
                    Divider()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .pullCard()
        }
        .sheet(item: $editing) { target in
            AvatarPicker(target: target, initial: avatars.preset(for: target))
                .zoomAppDialog()
        }
    }

    private var myIdentities: String {
        let names = [avatars.gitAuthor?.name, avatars.githubAuthor.map { "@" + $0.name }].compactMap { $0 }
        return names.isEmpty ? "Uses your configured Git author and connected GitHub account." : names.joined(separator: " · ")
    }
}

struct AvatarPicker: View {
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
        VStack(alignment: .leading, spacing: 16) {
            Text(target.title).font(.title2.bold())
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                ForEach(AvatarPreset.allCases) { preset in
                    Button { selection = preset } label: {
                        VStack(spacing: 6) {
                            AvatarArtwork(preset: preset, size: 48)
                            Text(preset.title).font(.caption2).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(selection == preset ? theme.pull.blue.opacity(0.17) : theme.pull.rail,
                                    in: RoundedRectangle(cornerRadius: 7))
                        .overlay {
                            if selection == preset {
                                RoundedRectangle(cornerRadius: 7).strokeBorder(theme.pull.blue)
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
                Button("Use default") { selection = nil }
                    .disabled(selection == nil)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save avatar") {
                    avatars.save(selection, for: target)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 490)
        .background(theme.pull.canvas)
    }
}

struct AvatarArtwork: View {
    let preset: AvatarPreset
    let size: CGFloat

    var body: some View {
        Image(preset.assetName)
            .resizable().scaledToFill()
            .frame(width: size, height: size)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}
