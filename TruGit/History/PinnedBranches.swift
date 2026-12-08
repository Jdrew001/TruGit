import SwiftUI

struct PinnedBranchesBar: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @State private var choosingBranches = false
    @State private var hoveredPin: String?

    let snapshot: RepositorySnapshot
    let pins: [RepositoryReference]
    let selectedID: String?
    let compact: Bool
    let select: (RepositoryReference) -> Void
    let toggle: (RepositoryReference) -> Void

    var body: some View {
        HStack(spacing: zoom(8)) {
            pinLabel
                .foregroundStyle(pins.isEmpty ? .secondary : theme.workspace.accent)
                .font(zoom.font(.caption).weight(.semibold))
                .fixedSize()
            if !pins.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: zoom(5)) {
                        ForEach(pins) { branch in chip(branch) }
                    }
                }
                .scrollIndicators(.hidden)
                .defaultScrollAnchor(.leading)
                .layoutPriority(1)
            } else {
                Spacer(minLength: 0)
            }
            Button {
                choosingBranches.toggle()
            } label: {
                Image(systemName: "plus")
                    .font(zoom.font(.caption).weight(.semibold))
                    .frame(width: zoom(23), height: zoom(23))
                    .background(theme.workspace.selection, in: RoundedRectangle(cornerRadius: zoom(5)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Manage pinned branches")
            .help("Pin local or remote branches")
            .popover(isPresented: $choosingBranches, arrowEdge: .bottom) {
                BranchPinPicker(snapshot: snapshot, pinnedIDs: Set(pins.map(\.id)), toggle: toggle)
            }
        }
        .padding(.horizontal, zoom(9))
        .frame(height: zoom(35))
        .background(theme.workspace.panel)
        .overlay(alignment: .bottom) { theme.workspace.divider.frame(height: 1) }
    }

    @ViewBuilder
    private var pinLabel: some View {
        if compact && !pins.isEmpty {
            Label("Pinned Branches", systemImage: "pin.fill").labelStyle(.iconOnly)
        } else {
            Label("Pinned Branches", systemImage: pins.isEmpty ? "pin" : "pin.fill")
        }
    }

    private func chip(_ branch: RepositoryReference) -> some View {
        let tint = snapshot.colors.color(for: branch, using: theme)
        let selected = selectedID == branch.id
        return Button { select(branch) } label: {
            HStack(spacing: zoom(5)) {
                Image(systemName: snapshot.isCheckedOut(branch) ? "checkmark" : branch.kind.icon)
                    .foregroundStyle(tint)
                Text(verbatim: branch.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .font(zoom.font(.caption).weight(.medium))
            .frame(maxWidth: zoom(155))
            .padding(.horizontal, zoom(7))
            .frame(height: zoom(23))
            .background(tint.opacity(selected || hoveredPin == branch.id ? 0.22 : 0.11),
                        in: RoundedRectangle(cornerRadius: zoom(5)))
            .overlay {
                RoundedRectangle(cornerRadius: zoom(5)).strokeBorder(tint.opacity(selected ? 0.65 : 0.24))
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered in
            if hovered { hoveredPin = branch.id }
            else if hoveredPin == branch.id { hoveredPin = nil }
        }
        .accessibilityLabel("Show pinned branch " + branch.name + " in graph")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help("Jump to " + branch.name + " · " + branch.locationLabel)
        .contextMenu {
            Button("Show in Graph", systemImage: "scope") { select(branch) }
            Button("Unpin Branch", systemImage: "pin.slash") { toggle(branch) }
        }
    }
}

private struct BranchPinPicker: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @State private var query = ""
    @FocusState private var searching: Bool

    let snapshot: RepositorySnapshot
    let pinnedIDs: Set<String>
    let toggle: (RepositoryReference) -> Void

    private var matches: [RepositoryReference] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return snapshot.references.filter { branch in
            branch.kind != .tag && (term.isEmpty || branch.name.localizedStandardContains(term))
        }.sorted {
            if $0.kind != $1.kind { return $0.kind == .local }
            return SidebarBranchOrder.ascending.precedes($0.name, $1.name)
        }
    }

    var body: some View {
        let branches = matches
        VStack(alignment: .leading, spacing: zoom(9)) {
            HStack {
                Text("Pin Branches").font(zoom.font(.headline))
                Spacer()
                if !pinnedIDs.isEmpty {
                    Text("\(pinnedIDs.count) pinned").font(zoom.font(.caption)).foregroundStyle(.secondary)
                }
            }
            TextField("Search branches", text: $query)
                .textFieldStyle(.roundedBorder)
                .font(zoom.font(.callout))
                .focused($searching)
            if branches.isEmpty {
                Text("No matching branches.")
                    .font(zoom.font(.callout))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: zoom(40), alignment: .leading)
            } else {
                ScrollView {
                    LazyVStack(spacing: zoom(2)) {
                        ForEach(branches) { branch in pickerRow(branch) }
                    }
                }
                .frame(height: zoom(min(250, CGFloat(branches.count) * 28)))
            }
        }
        .padding(zoom(12))
        .frame(width: zoom(304))
        .onAppear { searching = true }
    }

    private func pickerRow(_ branch: RepositoryReference) -> some View {
        let pinned = pinnedIDs.contains(branch.id)
        return Button { toggle(branch) } label: {
            HStack(spacing: zoom(8)) {
                Image(systemName: branch.kind.icon)
                    .foregroundStyle(snapshot.colors.color(for: branch, using: theme))
                    .frame(width: zoom(14))
                Text(verbatim: branch.name).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: zoom(5))
                Image(systemName: pinned ? "pin.fill" : "pin")
                    .foregroundStyle(pinned ? theme.workspace.accent : .secondary)
                    .frame(width: zoom(15))
            }
            .font(zoom.font(.callout))
            .padding(.horizontal, zoom(6))
            .frame(height: zoom(26))
            .background(pinned ? theme.workspace.selection : .clear, in: RoundedRectangle(cornerRadius: zoom(4)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel((pinned ? "Unpin " : "Pin ") + branch.name)
        .accessibilityAddTraits(pinned ? .isSelected : [])
        .help(branch.name + " · " + branch.locationLabel)
    }
}
