import AppKit
import SwiftUI

enum AppZoom: Int {
    case percent75 = 75
    case percent100 = 100
    case percent125 = 125
    case percent150 = 150
    case percent175 = 175

    static var initialValue: Self {
        Self(rawValue: UserDefaults.standard.integer(forKey: "historyGraphZoom")) ?? .percent100
    }

    var scale: CGFloat { CGFloat(rawValue) / 100 }
    var smaller: Self? { Self(rawValue: rawValue - 25) }
    var larger: Self? { Self(rawValue: rawValue + 25) }

    // Resolve sizes in layout so text and symbols draw at the window's backing resolution.
    func callAsFunction(_ points: CGFloat) -> CGFloat { points * scale }

    func font(_ style: Font.TextStyle, design: Font.Design = .default) -> Font {
        if self == .percent100 { return .system(style, design: design) }
        let textStyle: NSFont.TextStyle = switch style {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .caption: .caption1
        case .caption2: .caption2
        case .footnote: .footnote
        default: .body
        }
        let size = NSFont.preferredFont(forTextStyle: textStyle, options: [:]).pointSize
        return .system(size: self(size), weight: style == .headline ? .semibold : .regular, design: design)
    }
}

private struct AppZoomKey: EnvironmentKey {
    static let defaultValue: Binding<AppZoom> = .constant(.percent100)
}

extension EnvironmentValues {
    @Entry var workspaceViewport = CGSize(width: 860, height: 480)

    var appZoom: Binding<AppZoom> {
        get { self[AppZoomKey.self] }
        set { self[AppZoomKey.self] = newValue }
    }

    var appZoomLevel: AppZoom { appZoom.wrappedValue }
}

struct AppZoomViewport<Content: View>: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.appZoomLevel) private var zoom
    @ViewBuilder let content: () -> Content

    private let minimumSize = CGSize(width: 860, height: 480)

    var body: some View {
        GeometryReader { geometry in
            // Keep the scroll view inside the safe area when overflow enables scrolling.
            let topGap: CGFloat = 1
            let available = CGSize(width: geometry.size.width, height: max(0, geometry.size.height - topGap))
            let width = max(zoom(minimumSize.width), available.width)
            let height = max(zoom(minimumSize.height), available.height)
            ScrollView(overflow(in: available)) {
                content()
                    .environment(\.workspaceViewport, available)
                    .appZoomTypography()
                    .frame(width: width, height: height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .padding(.top, topGap)
        }
        .frame(minWidth: minimumSize.width, minHeight: minimumSize.height)
        .background(theme.workspace.history.ignoresSafeArea())
    }

    private func overflow(in available: CGSize) -> Axis.Set {
        var axes: Axis.Set = []
        if zoom(minimumSize.width) > available.width { axes.insert(.horizontal) }
        if zoom(minimumSize.height) > available.height { axes.insert(.vertical) }
        return axes
    }
}

struct AppZoomControls: View {
    @Environment(\.appZoom) private var binding

    var body: some View {
        let zoom = binding.wrappedValue
        HStack(spacing: zoom(6)) {
            Button("Zoom Out", systemImage: "minus.magnifyingglass") {
                if let smaller = zoom.smaller { binding.wrappedValue = smaller }
            }
            .labelStyle(.iconOnly)
            .help("Zoom out (⌘−)")
            .disabled(zoom.smaller == nil)
            Button("\(zoom.rawValue)%") { binding.wrappedValue = .percent100 }
                .monospacedDigit()
                .accessibilityLabel("Reset app zoom")
                .accessibilityValue("\(zoom.rawValue) percent")
                .help("Reset app zoom (⌘0)")
            Button("Zoom In", systemImage: "plus.magnifyingglass") {
                if let larger = zoom.larger { binding.wrappedValue = larger }
            }
            .labelStyle(.iconOnly)
            .help("Zoom in (⌘=)")
            .disabled(zoom.larger == nil)
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .padding(.horizontal, zoom(8))
        .fixedSize()
    }
}

struct AppZoomCommands: Commands {
    @Binding var zoom: AppZoom

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button("Zoom In") { if let larger = zoom.larger { zoom = larger } }
                .keyboardShortcut("=")
                .disabled(zoom.larger == nil)
            Button("Zoom Out") { if let smaller = zoom.smaller { zoom = smaller } }
                .keyboardShortcut("-")
                .disabled(zoom.smaller == nil)
            Button("Reset App Zoom") { zoom = .percent100 }
                .keyboardShortcut("0")
        }
    }
}

extension View {
    func appZoomTypography() -> some View { modifier(AppZoomTypography()) }
}

private struct AppZoomTypography: ViewModifier {
    @Environment(\.appZoomLevel) private var zoom

    func body(content: Content) -> some View {
        content.transformEnvironment(\.font) { font in
            if zoom != .percent100 { font = zoom.font(.body) }
        }
    }
}

struct AppZoomButtonLabel: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.font) private var font
    let title: Text
    var progress: String?

    var body: some View {
        (progress.map { Text($0) } ?? title)
            .font(zoom == .percent100 ? nil : font ?? zoom.font(.body))
            .actionGlimmer(progress != nil)
    }
}

extension Button where Label == AppZoomButtonLabel {
    init(zoomed title: LocalizedStringKey, progress: String? = nil, action: @escaping () -> Void) {
        self.init(action: action) { AppZoomButtonLabel(title: Text(title), progress: progress) }
    }

    init<S: StringProtocol>(zoomed title: S, action: @escaping () -> Void) {
        self.init(action: action) { AppZoomButtonLabel(title: Text(title)) }
    }
}
