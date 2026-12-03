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
    var neonGlowOpacity: Double { self == .cyberpunk2077 ? 0.42 : 0 }
}

extension EnvironmentValues {
    @Entry var appTheme: AppTheme = .trugit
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

    fileprivate static let trugit = Self(
        workspace: Workspace(
            history: Color(red: 0.034, green: 0.042, blue: 0.046),
            sidebar: Color(red: 0.078, green: 0.088, blue: 0.094),
            panel: Color(red: 0.122, green: 0.137, blue: 0.146),
            divider: Color(red: 0.17, green: 0.185, blue: 0.196),
            accent: Color(red: 0.38, green: 0.71, blue: 1),
            selection: Color(red: 0.135, green: 0.275, blue: 0.415),
            commitButton: .teal,
            commitButtonLabel: .white
        ),
        pull: Pull(
            canvas: Color(red: 0.055, green: 0.068, blue: 0.078),
            rail: Color(red: 0.076, green: 0.09, blue: 0.104),
            surface: Color(red: 0.101, green: 0.118, blue: 0.133),
            inset: Color(red: 0.068, green: 0.082, blue: 0.094),
            stroke: .white.opacity(0.12),
            mint: Color(red: 0.41, green: 0.89, blue: 0.77),
            violet: Color(red: 0.75, green: 0.65, blue: 0.99),
            amber: Color(red: 1, green: 0.72, blue: 0.42),
            blue: Color(red: 0.52, green: 0.74, blue: 1)
        ),
        patch: Patch(
            editor: Color(red: 0.046, green: 0.056, blue: 0.071),
            gutter: Color(red: 0.065, green: 0.078, blue: 0.096),
            hunk: Color(red: 0.087, green: 0.115, blue: 0.158),
            added: Color(red: 0.079, green: 0.148, blue: 0.142),
            removed: Color(red: 0.149, green: 0.084, blue: 0.112),
            addition: Color(red: 0.48, green: 0.83, blue: 0.69),
            deletion: Color(red: 1, green: 0.59, blue: 0.65),
            code: Color(red: 0.83, green: 0.88, blue: 0.94)
        ),
        branches: Branches(
            labels: [0x27E5FF, 0xB687FF, 0x24E4BE, 0xFF70CF, 0x60AAFF, 0xE696FF, 0x8AF9FA, 0x9399FF],
            strokes: [0x18B1D1, 0xA655F4, 0x18B69A, 0xE745AE, 0x3387FF, 0xC56FEA, 0x61C6D7, 0x7588F2],
            workingTree: NSColor.systemTeal.withAlphaComponent(0.86)
        )
    )

    fileprivate static let cyberpunk2077: Self = {
        let yellow = Color(rgb: 0xFCEE0A)
        let cyan = Color(rgb: 0x55E5F4)
        let canvas = Color(rgb: 0x090B12)
        let rail = Color(rgb: 0x121621)
        let surface = Color(rgb: 0x1A2030)
        return Self(
            workspace: Workspace(
                history: canvas,
                sidebar: rail,
                panel: surface,
                divider: Color(rgb: 0x343D52),
                accent: yellow,
                selection: Color(rgb: 0x234553),
                commitButton: yellow,
                commitButtonLabel: canvas
            ),
            pull: Pull(
                canvas: canvas,
                rail: rail,
                surface: surface,
                inset: Color(rgb: 0x0D111C),
                stroke: cyan.opacity(0.24),
                mint: Color(rgb: 0x6DF4C8),
                violet: Color(rgb: 0xFF7DC2),
                amber: Color(rgb: 0xFFB466),
                blue: cyan
            ),
            patch: Patch(
                editor: canvas,
                gutter: rail,
                hunk: Color(rgb: 0x152938),
                added: Color(rgb: 0x0C2725),
                removed: Color(rgb: 0x31192B),
                addition: Color(rgb: 0x81EDB7),
                deletion: Color(rgb: 0xFF93BE),
                code: Color(rgb: 0xDCE7F5)
            ),
            branches: Branches(
                labels: [0x55E5F4, 0xBF9BFF, 0x78F0AB, 0xFF7DC2, 0xFCEE0A, 0xFFA86F, 0x9DF5FF, 0x98ACFF],
                strokes: [0x28CDD9, 0x9F75E4, 0x46C77C, 0xF44C9C, 0xFCEE0A, 0xEA8C54, 0x70E2EE, 0x7F98F4],
                workingTree: NSColor(rgb: 0x55E5F4)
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
