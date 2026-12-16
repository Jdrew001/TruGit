import SwiftUI

struct PinnedBranchesBar: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var choosingBranches = false
    @State private var hoveredPin: String?
    @State private var hoveringPicker = false

    let snapshot: RepositorySnapshot
    let pins: [RepositoryReference]
    let selectedID: String?
    let compact: Bool
    let select: (RepositoryReference) -> Void
    let toggle: (RepositoryReference) -> Void

    var body: some View {
        HStack(spacing: zoom(8)) {
            managePins
            if pins.isEmpty {
                Spacer(minLength: 0)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: zoom(8)) {
                        ForEach(pins) { branch in chip(branch) }
                    }
                }
                .scrollIndicators(.hidden)
                .defaultScrollAnchor(.leading)
                .layoutPriority(1)
            }
        }
        .padding(.horizontal, zoom(10))
        .frame(height: zoom(39))
        .background(theme.workspace.sidebar.opacity(0.72))
        .overlay(alignment: .bottom) { theme.workspace.divider.opacity(0.55).frame(height: 1) }
    }

    private var managePins: some View {
        Button { choosingBranches.toggle() } label: {
            HStack(spacing: zoom(5)) {
                Image(systemName: pins.isEmpty ? "pin" : "pin.fill")
                if pins.isEmpty || !compact {
                    Text(pins.isEmpty ? "Pin branches" : "Pinned")
                }
                if !pins.isEmpty {
                    Image(systemName: "chevron.down").font(.system(size: zoom(8), weight: .semibold))
                }
            }
            .font(.system(size: zoom(11), weight: .regular))
            .foregroundStyle(.secondary)
            .padding(.horizontal, zoom(7))
            .frame(height: zoom(25))
            .background(.primary.opacity(hoveringPicker || choosingBranches ? 0.08 : 0),
                        in: RoundedRectangle(cornerRadius: zoom(6)))
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hoveringPicker = $0 }
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: hoveringPicker)
        .accessibilityLabel("Manage pinned branches")
        .help("Pin local or remote branches")
        .popover(isPresented: $choosingBranches, arrowEdge: .bottom) {
            BranchPinPicker(snapshot: snapshot, pinnedIDs: Set(pins.map(\.id)), toggle: toggle)
        }
    }

    private func chip(_ branch: RepositoryReference) -> some View {
        let selected = selectedID == branch.id || (selectedID == nil && snapshot.isCheckedOut(branch))
        let tint = theme.workspace.accent
        let behind = branch.upstreamBehindCount
        return Button { select(branch) } label: {
            HStack(spacing: zoom(5)) {
                if snapshot.isCheckedOut(branch) {
                    Image(systemName: "checkmark")
                        .font(.system(size: zoom(8), weight: .semibold))
                        .foregroundStyle(tint)
                }
                Text(verbatim: branch.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if behind > 0 { BranchBehindCount(count: behind).foregroundStyle(.secondary) }
            }
            .font(.system(size: zoom(11), weight: selected ? .medium : .regular, design: .monospaced))
            .foregroundStyle(selected ? tint : .primary.opacity(0.74))
            .frame(maxWidth: zoom(210))
            .padding(.horizontal, zoom(10))
            .frame(height: zoom(23))
            .background(.primary.opacity(hoveredPin == branch.id ? 0.10 : selected ? 0 : 0.055), in: Capsule())
            .overlay {
                Capsule().strokeBorder(selected ? tint.opacity(0.45) : .primary.opacity(0.08))
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered in
            if hovered { hoveredPin = branch.id }
            else if hoveredPin == branch.id { hoveredPin = nil }
        }
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: hoveredPin == branch.id)
        .animation(WorkspaceMotion.selection(reduceMotion: reduceMotion), value: selected)
        .accessibilityLabel("Show pinned branch " + branch.name + " in graph")
        .accessibilityValue(behind > 0 ? "\(behind) behind its upstream" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help("Jump to " + branch.name + " · " + branch.locationLabel)
        .appContextMenu {
            AppMenuItem("Show in Graph", systemImage: "scope") { select(branch) }
            branch.copyNameItem
            AppMenuItem("Unpin Branch", systemImage: "pin.slash") { toggle(branch) }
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
