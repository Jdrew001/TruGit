import SwiftUI

enum WorkspaceDropdown: Hashable {
    case repositories
    case actions
    case notifications

    var width: CGFloat {
        switch self {
        case .repositories: 460
        case .actions: 248
        case .notifications: 348
        }
    }
}

struct WorkspaceDropdownAnchors: SwiftUI.PreferenceKey {
    static var defaultValue: [WorkspaceDropdown: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [WorkspaceDropdown: Anchor<CGRect>], nextValue: () -> [WorkspaceDropdown: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    func workspaceDropdownAnchor(_ dropdown: WorkspaceDropdown) -> some View {
        anchorPreference(key: WorkspaceDropdownAnchors.self, value: .bounds) { [dropdown: $0] }
    }
}

struct WorkspaceDropdownHost<Content: View>: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let active: WorkspaceDropdown?
    let anchors: [WorkspaceDropdown: Anchor<CGRect>]
    let dismiss: () -> Void
    @ViewBuilder let content: (WorkspaceDropdown) -> Content

    var body: some View {
        GeometryReader { proxy in
            if let active, let anchor = anchors[active] {
                let trigger = proxy[anchor]
                let width = min(zoom(active.width), max(0, proxy.size.width - zoom(16)))
                let leading = active == .repositories ? trigger.minX : trigger.maxX - width
                let x = max(zoom(8), min(leading, proxy.size.width - width - zoom(8)))
                let cornerRadius = zoom(active == .repositories ? 16 : 14)
                let shape = RoundedRectangle(cornerRadius: cornerRadius)
                ZStack(alignment: .topLeading) {
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture(perform: dismiss)
                        .accessibilityHidden(true)
                    content(active)
                        .frame(width: width)
                        .clipShape(shape)
                        .background {
                            ZStack {
                                if !reduceTransparency { shape.fill(.regularMaterial) }
                                shape.fill(reduceTransparency ? theme.workspace.panel : theme.workspace.elevated)
                            }
                            .shadow(color: .black.opacity(0.6), radius: zoom(24), y: zoom(12))
                        }
                        .overlay {
                            shape.strokeBorder(theme.workspace.divider).allowsHitTesting(false)
                        }
                        .padding(.leading, x).padding(.top, trigger.maxY + zoom(active == .repositories ? 7.5 : 6))
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                }
                .onExitCommand(perform: dismiss)
            }
        }
        .allowsHitTesting(active != nil)
    }
}
