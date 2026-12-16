import SwiftUI

extension View {
    func workspaceSheet<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
                                      @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().modifier(WorkspaceModalSurface())
        }
    }

    func workspaceSheet<Item: Identifiable, Content: View>(item: Binding<Item?>,
                                                            @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        sheet(item: item) { value in
            content(value).modifier(WorkspaceModalSurface())
        }
    }

    func workspaceConfirmation(isPresented: Binding<Bool>, decision: WorkspaceDecision) -> some View {
        modifier(WorkspaceConfirmation(isPresented: isPresented) { decision })
    }

    func workspaceConfirmation<Item>(item: Binding<Item?>, decision: @escaping (Item) -> WorkspaceDecision) -> some View {
        let presented = Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        return modifier(WorkspaceConfirmation(isPresented: presented) { item.wrappedValue.map(decision) })
    }
}

private struct WorkspaceModalSurface: ViewModifier {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: zoom(14))
        return content
            .font(.system(size: zoom(12.5)))
            .tint(theme.workspace.accent)
            .preferredColorScheme(theme.colorScheme)
            .background {
                shape.fill(reduceTransparency ? theme.workspace.panel : theme.workspace.elevated)
                    .background(.regularMaterial, in: shape)
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(theme.workspace.divider).allowsHitTesting(false) }
            .background { WindowMenuEvents().accessibilityHidden(true) }
            .presentationBackground(.clear)
            .presentationCornerRadius(zoom(14))
    }
}

struct WorkspaceDecision {
    struct Action: Identifiable {
        let title: String
        var destructive = false
        var enabled = true
        let perform: () -> Void

        var id: String { title }
    }

    let title: String
    var message: String? = nil
    var icon = "exclamationmark.circle"
    var cancelTitle = "Cancel"
    var actions: [Action] = []
}

private struct WorkspaceConfirmation: ViewModifier {
    @Binding var isPresented: Bool
    let decision: () -> WorkspaceDecision?
    @State private var pending: (() -> Void)?

    func body(content: Content) -> some View {
        content.workspaceSheet(isPresented: $isPresented, onDismiss: runPending) {
            if let decision = decision() {
                WorkspaceDecisionCard(decision: decision, dismiss: { isPresented = false }) { action in
                    pending = action.perform
                    isPresented = false
                }
            }
        }
    }

    private func runPending() {
        let perform = pending
        pending = nil
        perform?()
    }
}

struct WorkspaceModalHeading: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let title: String
    var message: String? = nil
    var icon: String? = nil
    var destructive = false

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(7)) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: zoom(17), weight: .medium))
                    .foregroundStyle(destructive ? theme.patch.deletion : theme.workspace.accent)
                    .frame(width: zoom(34), height: zoom(34))
                    .background(theme.workspace.input, in: RoundedRectangle(cornerRadius: zoom(8)))
                    .accessibilityHidden(true)
            }
            Text(title).font(.system(size: zoom(15), weight: .semibold))
                .accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
            if let message {
                Text(message).font(.system(size: zoom(12.5))).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WorkspaceDecisionCard: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let decision: WorkspaceDecision
    let dismiss: () -> Void
    let choose: (WorkspaceDecision.Action) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WorkspaceModalHeading(title: decision.title, message: decision.message, icon: decision.icon,
                                  destructive: decision.actions.contains(where: \.destructive))
                .padding(zoom(19))
            theme.workspace.divider.frame(height: 1)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: zoom(8)) {
                    Spacer(minLength: 0)
                    footerButtons
                }
                VStack(alignment: .trailing, spacing: zoom(8)) {
                    footerButtons
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, zoom(15)).padding(.vertical, zoom(11))
            .background(theme.workspace.card)
        }
        .frame(width: zoom(414))
    }

    @ViewBuilder
    private var footerButtons: some View {
        Button(decision.cancelTitle, role: .cancel, action: dismiss).keyboardShortcut(.cancelAction)
        ForEach(decision.actions) { action in
            Button(action.title, role: action.destructive ? .destructive : nil) { choose(action) }
                .buttonStyle(.borderedProminent)
                .tint(action.destructive ? theme.patch.deletion.opacity(0.82) : theme.workspace.accent)
                .disabled(!action.enabled)
                .keyboardShortcut(decision.actions.count == 1 && !action.destructive ? .defaultAction : nil)
        }
    }
}

struct WorkspaceNameDialog: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing: Bool
    let title: String
    var message: String? = nil
    let field: String
    var placeholder: String? = nil
    @Binding var name: String
    let submitTitle: String
    var canSubmit = true
    let submit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: zoom(13)) {
                WorkspaceModalHeading(title: title, message: message)
                TextField(field, text: $name, prompt: placeholder.map(Text.init(verbatim:)))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel(field)
                    .focused($editing)
            }
            .padding(zoom(19))
            theme.workspace.divider.frame(height: 1)
            HStack(spacing: zoom(8)) {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(submitTitle) {
                    submit()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSubmit)
            }
            .padding(.horizontal, zoom(15)).padding(.vertical, zoom(11))
            .background(theme.workspace.card)
        }
        .frame(width: zoom(414))
        .defaultFocus($editing, true)
    }
}
