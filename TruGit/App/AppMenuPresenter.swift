import SwiftUI

/// A menu is a chain of non-key child panels. The originating window keeps its
/// first responder, including the insertion point in an editor or search field.
@MainActor
final class AppMenuPresenter: NSObject {
    static let shared = AppMenuPresenter()
    private weak var owner: NSWindow?
    private weak var source: NSView?
    private var panels: [MenuPanel] = []
    private var monitor: Any?
    private var pending: Task<Void, Never>?
    private var fromButton = false
    private var prefix = ""
    private var typedAt: TimeInterval = 0

    func show(items: [AppMenuItem], at point: NSPoint, in window: NSWindow,
              theme: AppTheme, zoom: AppZoom, source: NSView? = nil, anchor: NSRect? = nil) {
        dismiss()
        let items = items.normalized
        guard !items.isEmpty, let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? window.screen else { return }
        owner = window
        self.source = source
        fromButton = anchor != nil
        let frame = screen.visibleFrame.insetBy(dx: 6, dy: 6)
        let panel = MenuPanel(items: items, theme: theme, zoom: zoom, limit: frame)
        var top = point.y
        var left = point.x
        if let anchor {
            let visible = window.frame.intersection(frame)
            top = anchor.minY - zoom(5)
            // Prefer keeping the popup over its own window, especially for
            // status-bar actions. A short sheet may need the full screen.
            let above = anchor.maxY + zoom(5) + panel.frame.height
            if (top - panel.frame.height < visible.minY && above <= visible.maxY)
                || (top - panel.frame.height < frame.minY && frame.maxY - anchor.maxY > anchor.minY - frame.minY) {
                top = above
            }
            if left + panel.frame.width > visible.maxX { left = anchor.maxX - panel.frame.width }
        }
        present(panel, left: left, top: top)
        let center = NotificationCenter.default
        for event in [NSWindow.willCloseNotification, NSWindow.willMoveNotification, NSWindow.didResizeNotification,
                      NSWindow.didResignKeyNotification, NSWindow.willBeginSheetNotification] {
            center.addObserver(self, selector: #selector(closeMenu), name: event, object: window)
        }
        center.addObserver(self, selector: #selector(closeMenu), name: NSApplication.didResignActiveNotification, object: nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown,
                                                              .keyDown, .scrollWheel]) { [weak self] event in
            self?.handle(event) == true ? nil : event
        }
    }

    private func present(_ panel: MenuPanel, left: CGFloat, top: CGFloat) {
        let bounds = panel.limit
        let x = max(bounds.minX, min(left, bounds.maxX - panel.frame.width))
        let y = min(bounds.maxY, max(top, bounds.minY + panel.frame.height))
        panel.setFrameTopLeftPoint(.init(x: x.rounded(), y: y.rounded()))
        panels.append(panel)
        owner?.addChildWindow(panel, ordered: .above)
        panel.orderFront(nil)
        panel.revealSelection()
        NSAccessibility.post(element: panel, notification: .init(rawValue: "AXMenuOpened"))
    }

    func isPresented(in window: NSWindow?) -> Bool { !panels.isEmpty && owner === window }

    func dismiss(from view: NSView) {
        if source === view { dismiss() }
    }

    @objc private func closeMenu(_ notification: Notification) { dismiss() }

    private func dismiss() {
        guard !panels.isEmpty else { return }
        NotificationCenter.default.removeObserver(self)
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        removePanels(after: nil)
        source = nil
        owner = nil
        prefix = ""
    }

    private func removePanels(after panel: MenuPanel?) {
        pending?.cancel()
        pending = nil
        while let last = panels.last, last !== panel {
            panels.removeLast()
            owner?.removeChildWindow(last)
            last.orderOut(nil)
            NSAccessibility.post(element: last, notification: .init(rawValue: "AXMenuClosed"))
        }
    }

    fileprivate func hover(_ panel: MenuPanel, row: Int?) {
        guard panels.contains(panel) else { return }
        if panels.last !== panel {
            // Returning to the open submenu's row cancels a pending switch.
            pending?.cancel()
            guard row != panel.focused else { return }
            pending = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(190))
                guard !Task.isCancelled else { return }
                highlight(panel, row: row)
            }
        } else if row != panel.focused {
            highlight(panel, row: row)
        }
    }

    private func highlight(_ panel: MenuPanel, row: Int?) {
        removePanels(after: panel)
        panel.focus(row, keyboard: false)
        guard let row, !panel.items[row].children.isEmpty else { return }
        pending = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(130))
            if !Task.isCancelled { activate(panel, row: row, keyboard: false) }
        }
    }

    fileprivate func activate(_ panel: MenuPanel, row: Int, keyboard: Bool) {
        guard panels.contains(panel) else { return }
        let item = panel.items[row]
        guard item.isEnabled else { return }
        if item.children.isEmpty {
            dismiss()
            item.action()
            return
        }
        removePanels(after: panel)
        panel.focus(row, keyboard: keyboard)
        let child = MenuPanel(items: item.children, theme: panel.theme, zoom: panel.zoom, limit: panel.limit)
        let right = panel.frame.maxX - 2
        let left = right + child.frame.width <= panel.limit.maxX ? right : panel.frame.minX - child.frame.width + 2
        present(child, left: left, top: panel.top(of: row) + panel.inset)
        if keyboard { child.step(1) }
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard let panel = panels.last else { return false }
        if event.type != .keyDown {
            if let hovered = panels.first(where: { $0 === event.window }) {
                if event.type == .scrollWheel { removePanels(after: hovered) }
                return false
            }
            // A secondary click can be followed by scroll or momentum events
            // targeting the original view. Keep it stationary until the menu closes.
            if event.type == .scrollWheel, !fromButton, event.window === owner || event.window == nil {
                return true
            }
            let anchorHit = source.map { event.window === $0.window && $0.visibleRect.contains($0.convert(event.locationInWindow, from: nil)) } ?? false
            dismiss()
            return fromButton && anchorHit && event.type == .leftMouseDown && !event.modifierFlags.contains(.control)
        }
        pending?.cancel()
        if event.modifierFlags.contains(.command) { dismiss(); return false }
        switch event.keyCode {
        case 53, 48: dismiss()
        case 123:
            if panels.count > 1 { removePanels(after: panels[panels.count - 2]) }
            else { dismiss() }
        case 125: panel.step(1)
        case 126: panel.step(-1)
        case 115: panel.focus(nil); panel.step(1)
        case 119: panel.focus(nil); panel.step(-1)
        case 124, 36, 76, 49:
            if let row = panel.focused, event.keyCode != 124 || !panel.items[row].children.isEmpty {
                activate(panel, row: row, keyboard: true)
            }
        default:
            if let chars = event.charactersIgnoringModifiers, !chars.isEmpty {
                if event.timestamp - typedAt > 0.8 { prefix = "" }
                typedAt = event.timestamp
                prefix += chars.lowercased()
                if let row = panel.items.firstIndex(where: { $0.isEnabled && $0.title.lowercased().hasPrefix(prefix) }) {
                    panel.focus(row)
                }
            }
        }
        return true
    }
}

/// The table virtualizes large branch, repository and revision lists.
private final class MenuPanel: NSPanel, NSTableViewDelegate, NSTableViewDataSource {
    let items: [AppMenuItem]
    let theme: AppTheme
    let zoom: AppZoom
    let limit: NSRect
    let inset: CGFloat
    let hasIcons: Bool
    let hasAccessory: Bool
    private let table = NSTableView()
    private(set) var focused: Int?

    init(items: [AppMenuItem], theme: AppTheme, zoom: AppZoom, limit: NSRect) {
        self.items = items
        self.theme = theme
        self.zoom = zoom
        self.limit = limit
        inset = zoom(6)
        hasIcons = items.contains { $0.systemImage != nil }
        hasAccessory = items.contains { $0.isSelected || !$0.children.isEmpty }
        let font = NSFont.systemFont(ofSize: zoom(12.5))
        let labelWidth = items.reduce(CGFloat.zero) { max($0, ($1.title as NSString).size(withAttributes: [.font: font]).width) }
        let margins = zoom(32) + (hasIcons ? zoom(26) : 0) + (hasAccessory ? zoom(22) : 0)
        let width = min(limit.width, min(zoom(430), max(zoom(204), ceil(labelWidth + margins))))
        let contentHeight = items.reduce(CGFloat.zero) { $0 + zoom($1.isDivider ? 9 : 31) }
        let height = min(limit.height, ceil(contentHeight + inset * 2))
        super.init(contentRect: .init(x: 0, y: 0, width: width, height: height),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        worksWhenModal = true
        acceptsMouseMovedEvents = true
        appearance = NSAppearance(named: theme.colorScheme == .dark ? .darkAqua : .aqua)
        let surface = NSVisualEffectView(frame: .init(origin: .zero, size: frame.size))
        surface.material = .popover
        surface.state = .active
        surface.wantsLayer = true
        let radius = zoom(14)
        // Behind-window material is composited separately from the layer.
        // Clip both so translucent square corners don't leak past the border.
        surface.maskImage = NSImage(size: frame.size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        surface.layer?.cornerRadius = radius
        surface.layer?.masksToBounds = true
        surface.layer?.borderWidth = 1
        surface.layer?.borderColor = NSColor(theme.workspace.divider).cgColor
        let fill = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? theme.workspace.panel : theme.workspace.elevated
        let background = NSView(frame: surface.bounds)
        background.wantsLayer = true
        background.layer?.backgroundColor = NSColor(fill).cgColor
        surface.addSubview(background)
        contentView = surface

        let scroll = NSScrollView(frame: surface.bounds.insetBy(dx: inset, dy: inset))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = contentHeight > scroll.bounds.height
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        surface.addSubview(scroll)
        table.style = .plain
        table.backgroundColor = .clear
        table.headerView = nil
        table.intercellSpacing = .zero
        table.selectionHighlightStyle = .none
        table.focusRingType = .none
        table.usesAutomaticRowHeights = false
        table.setAccessibilityRole(.menu)
        let column = NSTableColumn(identifier: .init("actions"))
        column.width = scroll.contentSize.width
        table.addTableColumn(column)
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        scroll.documentView = table
        table.reloadData()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat { zoom(items[row].isDivider ? 9 : 31) }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("menu-row")
        let button = tableView.makeView(withIdentifier: identifier, owner: nil) as? MenuRow ?? MenuRow()
        button.identifier = identifier
        button.configure(panel: self, row: row)
        return button
    }

    func revealSelection() {
        if let row = items.firstIndex(where: \.isSelected) { table.scrollRowToVisible(row) }
    }

    func top(of row: Int) -> CGFloat {
        convertToScreen(table.convert(table.rect(ofRow: row), to: nil)).maxY
    }

    func focus(_ row: Int?, keyboard: Bool = true) {
        let previous = focused
        focused = row
        if let previous { table.view(atColumn: 0, row: previous, makeIfNecessary: false)?.needsDisplay = true }
        if let row {
            // Scrolling a partially visible row under the pointer can trigger
            // another mouseEntered and shift the menu again.
            if keyboard { table.scrollRowToVisible(row) }
            if let button = table.view(atColumn: 0, row: row, makeIfNecessary: keyboard) {
                button.needsDisplay = true
                if keyboard { NSAccessibility.post(element: button, notification: .focusedUIElementChanged) }
            }
        }
    }

    func step(_ delta: Int) {
        var next = focused ?? (delta > 0 ? -1 : 0)
        for _ in items.indices {
            next = (next + delta + items.count) % items.count
            if items[next].isEnabled { focus(next); return }
        }
    }
}

private final class MenuRow: NSButton {
    weak var panel: MenuPanel?
    var row = 0
    private var tracking: NSTrackingArea?

    func configure(panel: MenuPanel, row: Int) {
        self.panel = panel
        self.row = row
        let item = panel.items[row]
        isBordered = false
        isEnabled = item.isEnabled
        title = item.title
        target = self
        action = #selector(invoke)
        setAccessibilityElement(!item.isDivider)
        setAccessibilityRole(.menuItem)
        setAccessibilityLabel(item.title)
        setAccessibilityValue(item.isSelected ? "Selected" : nil)
        setAccessibilityHelp(item.children.isEmpty ? nil : "Submenu")
        toolTip = item.title.count > 42 ? item.title : nil
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
                                  owner: self, userInfo: nil)
        tracking = area
        addTrackingArea(area)
    }

    override func mouseEntered(with event: NSEvent) {
        if let panel { AppMenuPresenter.shared.hover(panel, row: isEnabled ? row : nil) }
    }

    @objc private func invoke() {
        if let panel { AppMenuPresenter.shared.activate(panel, row: row, keyboard: false) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let panel else { return }
        let item = panel.items[row]
        let zoom = panel.zoom
        let palette = panel.theme.workspace
        if item.isDivider {
            NSColor(palette.divider).setFill()
            NSRect(x: zoom(7), y: bounds.midY.rounded(), width: bounds.width - zoom(14), height: 1).fill()
            return
        }
        let active = isEnabled && (panel.focused == row || isHighlighted)
        let destructive = item.role == .destructive
        if active {
            NSColor(destructive ? panel.theme.patch.deletion.opacity(0.16) : palette.accent).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: zoom(1)), xRadius: zoom(6), yRadius: zoom(6)).fill()
        }
        let foreground = destructive ? panel.theme.patch.deletion : active ? palette.commitButtonLabel : palette.primary
        let secondary = active || destructive ? foreground : palette.secondary
        let opacity = isEnabled ? 1.0 : 0.4
        func symbol(_ name: String, center: CGFloat, size: CGFloat, color: Color) {
            let config = NSImage.SymbolConfiguration(pointSize: zoom(size), weight: .medium)
                .applying(.init(paletteColors: [NSColor(color)]))
            guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else { return }
            let rect = NSRect(x: center - image.size.width / 2, y: bounds.midY - image.size.height / 2,
                              width: image.size.width, height: image.size.height)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity, respectFlipped: true, hints: nil)
        }
        if let icon = item.systemImage {
            symbol(icon, center: zoom(16.5), size: 13, color: item.tint ?? secondary)
        }
        if item.isSelected || !item.children.isEmpty {
            symbol(item.isSelected ? "checkmark" : "chevron.right", center: bounds.maxX - zoom(15),
                   size: item.isSelected ? 12 : 10, color: item.isSelected && !active ? palette.accentText : secondary)
        }
        let x = zoom(panel.hasIcons ? 34 : 8)
        let width = bounds.width - x - zoom(panel.hasAccessory ? 30 : 8)
        let font = NSFont.systemFont(ofSize: zoom(12.5))
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingMiddle
        let text = NSAttributedString(string: item.title, attributes: [
            .font: font, .foregroundColor: NSColor(foreground.opacity(opacity)), .paragraphStyle: style
        ])
        text.draw(in: NSRect(x: x, y: (bounds.height - text.size().height) / 2, width: width, height: text.size().height))
    }
}
