import AppKit
import SwiftUI

enum AppTheme: String, CaseIterable {
    case trugit
    case cyberpunk2077

    var title: String {
        switch self {
        case .trugit: "TruGit Dark"
        case .cyberpunk2077: "Cyberpunk 2077"
        }
    }

    private var palette: ThemePalette {
        switch self {
        case .trugit: .trugit
        case .cyberpunk2077: .cyberpunk2077
        }
    }

    var workspace: ThemePalette.Workspace { palette.workspace }
    var pull: ThemePalette.Pull { palette.pull }
    var patch: ThemePalette.Patch { palette.patch }
    var branches: ThemePalette.Branches { palette.branches }
    var neonGlowOpacity: Double { self == .cyberpunk2077 ? 0.65 : 0.18 }
}

extension EnvironmentValues {
    @Entry var appTheme: AppTheme = .trugit
}

enum WorkspaceMotion {
    static func selection(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .snappy(duration: 0.24, extraBounce: 0.04)
    }

    static func panel(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .smooth(duration: 0.3)
    }
}

extension View {
    /// Apply to the label so the highlight follows the glyphs and leaves the button hit area intact.
    func actionGlimmer(_ active: Bool = true) -> some View {
        modifier(ActionGlimmer(active: active))
    }
}

private struct ActionGlimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let active: Bool

    func body(content: Content) -> some View {
        if active && !reduceMotion {
            content.mask {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { tick in
                    let cycle = 1.5
                    let phase = tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle) / cycle
                    let center = phase * 1.7 - 0.35
                    LinearGradient(colors: [.white.opacity(0.58), .white, .white.opacity(0.58)],
                                   startPoint: UnitPoint(x: center - 0.4, y: 0.5),
                                   endPoint: UnitPoint(x: center + 0.4, y: 0.5))
                }
            }
        } else {
            content
        }
    }
}

struct ThemePalette {
    struct Workspace {
        let history: Color
        let sidebar: Color
        let panel: Color
        let divider: Color
        let accent: Color
        let selection: Color
        let commitButton: Color
        let commitButtonLabel: Color
    }

    struct Pull {
        let canvas: Color
        let rail: Color
        let surface: Color
        let inset: Color
        let stroke: Color
        let mint: Color
        let violet: Color
        let amber: Color
        let blue: Color
    }

    struct Patch {
        let editor: Color
        let gutter: Color
        let hunk: Color
        let added: Color
        let removed: Color
        let addition: Color
        let deletion: Color
        let code: Color
    }

    struct Branches {
        let labels: [NSColor]
        let strokes: [NSColor]
        let workingTree: NSColor

        init(labels: [UInt32], strokes: [UInt32], workingTree: NSColor) {
            self.labels = labels.map(NSColor.init(rgb:))
            self.strokes = strokes.map(NSColor.init(rgb:))
            self.workingTree = workingTree
        }
    }

    let workspace: Workspace
    let pull: Pull
    let patch: Patch
    let branches: Branches

    fileprivate static let trugit: Self = {
        let canvas = Color(rgb: 0x101216)
        let rail = Color(rgb: 0x16181D)
        let surface = Color(rgb: 0x1C1F26)
        let blue = Color(rgb: 0x64B5FF)
        let green = Color(rgb: 0x34D399)
        return Self(
            workspace: Workspace(
                history: canvas,
                sidebar: rail,
                panel: surface,
                divider: Color(rgb: 0x2A2D34),
                accent: blue,
                selection: Color(rgb: 0x1A344C),
                commitButton: Color(rgb: 0x0A84FF),
                commitButtonLabel: .black
            ),
            pull: Pull(
                canvas: canvas,
                rail: rail,
                surface: surface,
                inset: Color(rgb: 0x121419),
                stroke: .white.opacity(0.09),
                mint: green,
                violet: Color(rgb: 0xB17AF4),
                amber: Color(rgb: 0xF2A346),
                blue: blue
            ),
            patch: Patch(
                editor: canvas,
                gutter: rail,
                hunk: Color(rgb: 0x172A3C),
                added: Color(rgb: 0x112B24),
                removed: Color(rgb: 0x301B22),
                addition: green,
                deletion: Color(rgb: 0xFA727A),
                code: Color(rgb: 0xD6DDE6)
            ),
            branches: Branches(
                labels: [0x38BDF8, 0x818CF8, 0x34D399, 0xED92BE, 0x64B5FF, 0xFBBF24, 0xCADC82, 0xB49AFC],
                strokes: [0x38BDF8, 0x818CF8, 0x34D399, 0xCF78A5, 0x5495D5, 0xD8A340, 0xA6BB61, 0x977DDC],
                workingTree: NSColor(rgb: 0x34D399)
            )
        )
    }()

    fileprivate static let cyberpunk2077: Self = {
        let yellow = Color(rgb: 0xFCEE0A)
        let cyan = Color(rgb: 0x25D5E5)
        let canvas = Color(rgb: 0x090C11)
        let rail = Color(rgb: 0x14181F)
        let surface = Color(rgb: 0x1B222C)
        return Self(
            workspace: Workspace(
                history: canvas,
                sidebar: rail,
                panel: surface,
                divider: Color(rgb: 0x303B49),
                accent: yellow,
                selection: Color(rgb: 0x173D49),
                commitButton: yellow,
                commitButtonLabel: canvas
            ),
            pull: Pull(
                canvas: canvas,
                rail: rail,
                surface: surface,
                inset: Color(rgb: 0x10141D),
                stroke: cyan.opacity(0.19),
                mint: Color(rgb: 0x37E3A5),
                violet: Color(rgb: 0xF75CB2),
                amber: Color(rgb: 0xF7A649),
                blue: cyan
            ),
            patch: Patch(
                editor: canvas,
                gutter: rail,
                hunk: Color(rgb: 0x152938),
                added: Color(rgb: 0x0C2725),
                removed: Color(rgb: 0x31192B),
                addition: Color(rgb: 0x43E4A0),
                deletion: Color(rgb: 0xFF628E),
                code: Color(rgb: 0xD9E0EA)
            ),
            branches: Branches(
                labels: [0x25D5E5, 0xAC75FF, 0x43E4A0, 0xF75CB2, 0xFCEE0A, 0xF79449, 0x44AFFB, 0x8994FA],
                strokes: [0x1BCADC, 0x9A5DF3, 0x2FCE89, 0xF0449B, 0xEBDC0D, 0xE78136, 0x3C9BF2, 0x7583F0],
                workingTree: NSColor(rgb: 0x25D5E5)
            )
        )
    }()
}

private extension Color {
    init(rgb: UInt32) { self.init(nsColor: NSColor(rgb: rgb)) }
}

private extension NSColor {
    convenience init(rgb: UInt32) {
        self.init(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                  green: CGFloat((rgb >> 8) & 255) / 255,
                  blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}
