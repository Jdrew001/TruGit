import SwiftUI

/// Shared by SwiftUI controls and the AppKit commit graph. Menu construction is
/// deferred until opening, so a branch list isn't built for every visible row.
struct AppMenuItem {
    let title: String
    var systemImage: String?
    var tint: Color?
    var role: ButtonRole?
    var isEnabled: Bool
    var isSelected: Bool
    var action: () -> Void
    var children: [AppMenuItem] = []
    var isDivider = false

    init(_ title: String, systemImage: String? = nil, tint: Color? = nil, role: ButtonRole? = nil,
         isEnabled: Bool = true, isSelected: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.role = role
        self.isEnabled = isEnabled
        self.isSelected = isSelected
        self.action = action
    }

    static var divider: Self {
        var item = Self("", isEnabled: false) {}
        item.isDivider = true
        return item
    }

    static func submenu(_ title: String, systemImage: String? = nil, isEnabled: Bool = true,
                        @AppMenuBuilder content: () -> [Self]) -> Self {
        let items = content().normalized
        var item = Self(title, systemImage: systemImage, isEnabled: isEnabled && !items.isEmpty) {}
        item.children = items
        return item
    }
}

extension Array where Element == AppMenuItem {
    var normalized: Self {
        var result = Self()
        for item in self where !item.isDivider || result.last?.isDivider == false {
            result.append(item)
        }
        if result.last?.isDivider == true { result.removeLast() }
        return result
    }
}

@resultBuilder
enum AppMenuBuilder {
    static func buildExpression(_ item: AppMenuItem) -> [AppMenuItem] { [item] }
    static func buildExpression(_ items: [AppMenuItem]) -> [AppMenuItem] { items }
    static func buildBlock(_ items: [AppMenuItem]...) -> [AppMenuItem] { items.flatMap { $0 } }
    static func buildArray(_ items: [[AppMenuItem]]) -> [AppMenuItem] { items.flatMap { $0 } }
    static func buildEither(first items: [AppMenuItem]) -> [AppMenuItem] { items }
    static func buildEither(second items: [AppMenuItem]) -> [AppMenuItem] { items }
    static func buildOptional(_ items: [AppMenuItem]?) -> [AppMenuItem] { items ?? [] }
}

extension View {
    func appContextMenu(@AppMenuBuilder _ items: @escaping () -> [AppMenuItem]) -> some View {
        overlay {
            MenuAnchor(items: items).accessibilityHidden(true)
        }
    }
}

struct AppMenu<Label: View>: View {
    @State private var source = MenuSource()
    let items: () -> [AppMenuItem]
    let label: Label

    init(@AppMenuBuilder content: @escaping () -> [AppMenuItem], @ViewBuilder label: () -> Label) {
        self.items = content
        self.label = label()
    }

    init(_ title: String, systemImage: String? = nil, @AppMenuBuilder content: @escaping () -> [AppMenuItem])
    where Label == AppMenuTitle {
        items = content
        label = AppMenuTitle(title: title, systemImage: systemImage)
    }

    var body: some View {
        Button { source.view?.open(items()) } label: {
            label.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background { MenuAnchor(source: source).accessibilityHidden(true) }
        .accessibilityHint("Opens menu")
    }
}

struct AppMenuTitle: View {
    let title: String
    let systemImage: String?
    var body: some View {
        if let systemImage { Label(title, systemImage: systemImage) }
        else { Label(title, systemImage: "chevron.down").labelStyle(.titleAndIcon) }
    }
}

struct AppPicker<Value: Hashable>: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.appZoomLevel) private var zoom
    private var showsLabel = true

    func labelsHidden() -> Self {
        var copy = self
        copy.showsLabel = false
        return copy
    }
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false
    let label: String
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> String

    init(_ label: String, selection: Binding<Value>, options: [Value], title: @escaping (Value) -> String) {
        self.label = label
        _selection = selection
        self.options = options
        self.title = title
    }

    var body: some View {
        let value = options.contains(selection) ? title(selection) : "Choose…"
        HStack(spacing: zoom(8)) {
            if showsLabel { Text(label) }
            AppMenu {
                for option in options {
                    AppMenuItem(title(option), isSelected: selection == option) { selection = option }
                }
            } label: {
                HStack(spacing: zoom(10)) {
                    Text(verbatim: value).lineLimit(1).truncationMode(.middle)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: zoom(10), weight: .medium))
                        .foregroundStyle(theme.workspace.secondary)
                }
                .font(.system(size: zoom(12.5)))
                .foregroundStyle(theme.workspace.primary)
                .padding(.horizontal, zoom(10)).frame(minHeight: zoom(28))
                .background(hovered ? theme.workspace.segmentActive : theme.workspace.input,
                            in: RoundedRectangle(cornerRadius: zoom(7)))
                .overlay { RoundedRectangle(cornerRadius: zoom(7)).strokeBorder(theme.workspace.divider) }
            }
            .onHover { hovered = $0 }
            .opacity(enabled && !options.isEmpty ? 1 : 0.45)
            .disabled(options.isEmpty)
            .accessibilityLabel(label).accessibilityValue(value)
        }
    }
}

@MainActor private final class MenuSource {
    weak var view: MenuAnchorView?
}

private struct MenuAnchor: NSViewRepresentable {
    @Environment(\.appTheme) var theme
    @Environment(\.appZoomLevel) var zoom
    @Environment(\.isEnabled) var enabled
    var source: MenuSource?
    var items: (() -> [AppMenuItem])?

    func makeNSView(context: Context) -> MenuAnchorView { MenuAnchorView() }

    func updateNSView(_ view: MenuAnchorView, context: Context) {
        source?.view = view
        view.items = enabled ? items : nil
        view.theme = theme
        view.zoom = zoom
    }

    static func dismantleNSView(_ view: MenuAnchorView, coordinator: ()) {
        AppMenuPresenter.shared.dismiss(from: view)
        view.items = nil
    }
}

/// Only claim contextual clicks. Normal clicks, drags, text selection, scroll
/// events and pointer tracking continue to the underlying SwiftUI control.
private final class MenuAnchorView: NSView {
    var items: (() -> [AppMenuItem])?
    var theme = AppTheme.defaultTheme
    var zoom = AppZoom.percent100

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard items != nil, let event = NSApp.currentEvent,
              event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
        else { return nil }
        return super.hitTest(point)
    }

    override func rightMouseDown(with event: NSEvent) { open(items?() ?? [], event: event) }
    override func mouseDown(with event: NSEvent) { rightMouseDown(with: event) }

    func open(_ menu: [AppMenuItem], event: NSEvent? = nil) {
        guard let window else { return }
        let anchor = window.convertToScreen(convert(bounds, to: nil))
        let location = event.map { window.convertPoint(toScreen: $0.locationInWindow) }
        AppMenuPresenter.shared.show(items: menu, at: location ?? NSPoint(x: anchor.minX, y: anchor.minY),
                                     in: window, theme: theme, zoom: zoom, source: self,
                                     anchor: event == nil ? anchor : nil)
    }
}

/// Use the editor's validated commands, so spelling suggestions, substitutions,
/// undo and paste still target the correct responder. Only install this bridge
/// in TruGit windows. Save, open and system permission panels own their menus.
struct WindowMenuEvents: NSViewRepresentable {
    @Environment(\.appTheme) private var theme
    @Environment(\.appZoomLevel) private var zoom

    func makeNSView(context: Context) -> Observer { Observer() }

    func updateNSView(_ view: Observer, context: Context) {
        view.theme = theme
        view.zoom = zoom
    }

    final class Observer: NSView {
        var theme = AppTheme.defaultTheme
        var zoom = AppZoom.percent100
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
            super.viewWillMove(toWindow: newWindow)
            guard newWindow != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
                self?.showContextMenu(event) == true ? nil : event
            }
        }

        private func showContextMenu(_ event: NSEvent) -> Bool {
            guard event.type == .rightMouseDown || event.modifierFlags.contains(.control),
                  let window, window === event.window, let root = window.contentView,
                  let hit = root.hitTest(root.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow)
            else { return false }
            // Handle Control-click before SwiftUI can treat it as a primary
            // click on the button beneath the contextual menu anchor.
            if let anchor = hit as? MenuAnchorView {
                anchor.rightMouseDown(with: event)
                return true
            }
            let editor: NSTextView
            if let text = hit as? NSTextView, text.isSelectable {
                editor = text
            } else if let field = hit as? NSTextField, field.isSelectable, field.isEnabled, !(field is NSSecureTextField),
                      window.makeFirstResponder(field), let text = field.currentEditor() as? NSTextView {
                editor = text
            } else { return false }
            guard !(editor.delegate is NSSecureTextField), let menu = editor.menu(for: event) else { return false }
            menu.update()
            let items = commands(menu)
            guard !items.isEmpty else { return false }
            AppMenuPresenter.shared.show(items: items, at: window.convertPoint(toScreen: event.locationInWindow),
                                         in: window, theme: theme, zoom: zoom, source: editor)
            return true
        }

        private func commands(_ menu: NSMenu) -> [AppMenuItem] {
            menu.items.compactMap { item in
                if item.isHidden || item.isAlternate { return nil }
                if item.isSeparatorItem { return .divider }
                guard !item.title.isEmpty else { return nil }
                if let child = item.submenu {
                    let children = commands(child)
                    guard !children.isEmpty else { return nil }
                    return .submenu(item.title, isEnabled: item.isEnabled) { children }
                }
                return AppMenuItem(item.title, isEnabled: item.isEnabled, isSelected: item.state == .on) {
                    let index = menu.index(of: item)
                    if index >= 0 && item.isEnabled { menu.performActionForItem(at: index) }
                }
            }.normalized
        }
    }
}
