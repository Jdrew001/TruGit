import AppKit
import SwiftUI

enum AppTheme: String, CaseIterable, Sendable {
    case sequoiaObsidian = "sequoia-obsidian"
    case sonomaDaylight = "sonoma-daylight"
    case xcodeMidnight = "xcode-midnight"
    case notesWarmPaper = "notes-warm-paper"
    case linearGraphite = "linear-graphite"
    case montereyDeepFrost = "monterey-deep-frost"
    case cupertinoOLED = "cupertino-oled"
    case sageBotanical = "sage-botanical"
    case roseQuartzDusk = "rose-quartz-dusk"
    case highContrast = "high-contrast-aaa"

    static let preferenceKey = "appTheme"
    static let defaultTheme = AppTheme.sequoiaObsidian

    static func migratePreference(in defaults: UserDefaults) {
        guard let value = defaults.object(forKey: preferenceKey) else { return }
        if let id = value as? String, AppTheme(rawValue: id) != nil { return }
        defaults.set(defaultTheme.rawValue, forKey: preferenceKey)
    }

    private var palette: ThemePalette {
        switch self {
        case .sequoiaObsidian: .sequoiaObsidian
        case .sonomaDaylight: .sonomaDaylight
        case .xcodeMidnight: .xcodeMidnight
        case .notesWarmPaper: .notesWarmPaper
        case .linearGraphite: .linearGraphite
        case .montereyDeepFrost: .montereyDeepFrost
        case .cupertinoOLED: .cupertinoOLED
        case .sageBotanical: .sageBotanical
        case .roseQuartzDusk: .roseQuartzDusk
        case .highContrast: .highContrast
        }
    }

    var title: String { palette.title }
    var colorScheme: ColorScheme { palette.colorScheme }
    var workspace: ThemePalette.Workspace { palette.workspace }
    var pull: ThemePalette.Pull { palette.pull }
    var patch: ThemePalette.Patch { palette.patch }
    var branches: ThemePalette.Branches { palette.branches }
    var syntax: ThemePalette.Syntax { palette.syntax }
}

extension EnvironmentValues {
    @Entry var appTheme: AppTheme = .defaultTheme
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
        let window, titlebar, sidebar, history, panel, elevated, card, input, segmentActive: Color
        let divider, subtle, focus: Color
        let primary, secondary, muted: Color
        let accent, selection, accentText: Color

        var commitButton: Color { accent }
        var commitButtonLabel: Color { accent.contrastingLabel }
    }

    struct Status {
        let added, addedBackground, modified, modifiedBackground, deleted, deletedBackground: Color
    }

    struct Syntax {
        let keyword, string, type: Color
    }

    struct Pull {
        let canvas, rail, surface, inset, stroke: Color
        let mint, violet, amber, blue: Color
    }

    struct Patch {
        let editor, gutter, hunk, added, removed, warning, addition, deletion, code: Color
    }

    struct Branches {
        let lanes: [NSColor]
        let workingTree: NSColor
    }

    let title: String
    let colorScheme: ColorScheme
    let workspace: Workspace
    let pull: Pull
    let patch: Patch
    let branches: Branches
    let syntax: Syntax

    private init(_ title: String, _ colorScheme: ColorScheme, workspace: Workspace, status: Status,
                 lanes: [UInt32], syntax: Syntax) {
        self.title = title
        self.colorScheme = colorScheme
        self.workspace = workspace
        self.syntax = syntax
        pull = Pull(canvas: workspace.history, rail: workspace.panel, surface: workspace.card,
                    inset: workspace.input, stroke: workspace.subtle, mint: status.added,
                    violet: syntax.type, amber: status.modified, blue: workspace.accentText)
        patch = Patch(editor: workspace.history, gutter: workspace.panel, hunk: workspace.selection,
                      added: status.addedBackground, removed: status.deletedBackground,
                      warning: status.modifiedBackground, addition: status.added, deletion: status.deleted,
                      code: workspace.primary)
        branches = Branches(lanes: lanes.map { NSColor(Color(rgb: $0)) }, workingTree: NSColor(status.added))
    }
}

extension Color {
    // A tinted badge uses accentText, but a solid action needs contrast against its fill.
    var contrastingLabel: Color {
        guard let rgb = NSColor(self).usingColorSpace(.sRGB) else { return .primary }
        func linear(_ channel: CGFloat) -> CGFloat {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent)
            + 0.0722 * linear(rgb.blueComponent)
        return luminance > 0.179 ? .black : .white
    }

    fileprivate init(rgb: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255, opacity: alpha)
    }
}

private extension ThemePalette {
    static let sequoiaObsidian = Self(
        "Sequoia Obsidian", .dark,
        workspace: Workspace(
            window: .init(rgb: 0x090B0E), titlebar: .init(rgb: 0x16181D, alpha: 0.90),
            sidebar: .init(rgb: 0x16181D, alpha: 0.88), history: .init(rgb: 0x0E1014),
            panel: .init(rgb: 0x14161B), elevated: .init(rgb: 0x1C1F26, alpha: 0.95),
            card: .init(rgb: 0xFFFFFF, alpha: 0.03), input: .init(rgb: 0x000000, alpha: 0.28),
            segmentActive: .init(rgb: 0xFFFFFF, alpha: 0.12), divider: .init(rgb: 0xFFFFFF, alpha: 0.06),
            subtle: .init(rgb: 0xFFFFFF, alpha: 0.04), focus: .init(rgb: 0x0A84FF, alpha: 0.60),
            primary: .init(rgb: 0xF5F5F7), secondary: .init(rgb: 0xF5F5F7, alpha: 0.72),
            muted: .init(rgb: 0xF5F5F7, alpha: 0.40), accent: .init(rgb: 0x0A84FF),
            selection: .init(rgb: 0x0A84FF, alpha: 0.16), accentText: .init(rgb: 0x64B5FF)
        ),
        status: Status(
            added: .init(rgb: 0x34D399), addedBackground: .init(rgb: 0x10B981, alpha: 0.09),
            modified: .init(rgb: 0xFBBF24), modifiedBackground: .init(rgb: 0xF59E0B, alpha: 0.10),
            deleted: .init(rgb: 0xFB7185), deletedBackground: .init(rgb: 0xF43F5E, alpha: 0.10)
        ),
        lanes: [0x38BDF8, 0x34D399, 0x818CF8, 0xFBBF24],
        syntax: Syntax(keyword: .init(rgb: 0x7DD3FC), string: .init(rgb: 0xFCD34D), type: .init(rgb: 0xA5B4FC))
    )

    static let sonomaDaylight = Self(
        "Sonoma Daylight", .light,
        workspace: Workspace(
            window: .init(rgb: 0xECEEF2), titlebar: .init(rgb: 0xF6F7F9, alpha: 0.88),
            sidebar: .init(rgb: 0xF1F3F6, alpha: 0.86), history: .init(rgb: 0xFFFFFF),
            panel: .init(rgb: 0xF7F8FA), elevated: .init(rgb: 0xFFFFFF, alpha: 0.96),
            card: .init(rgb: 0x000000, alpha: 0.025), input: .init(rgb: 0x000000, alpha: 0.05),
            segmentActive: .init(rgb: 0xFFFFFF), divider: .init(rgb: 0x000000, alpha: 0.08),
            subtle: .init(rgb: 0x000000, alpha: 0.045), focus: .init(rgb: 0x007AFF, alpha: 0.55),
            primary: .init(rgb: 0x1D1D1F), secondary: .init(rgb: 0x1D1D1F, alpha: 0.72),
            muted: .init(rgb: 0x1D1D1F, alpha: 0.45), accent: .init(rgb: 0x007AFF),
            selection: .init(rgb: 0x007AFF, alpha: 0.12), accentText: .init(rgb: 0x0062CC)
        ),
        status: Status(
            added: .init(rgb: 0x15803D), addedBackground: .init(rgb: 0x16A34A, alpha: 0.09),
            modified: .init(rgb: 0xB45309), modifiedBackground: .init(rgb: 0xD97706, alpha: 0.10),
            deleted: .init(rgb: 0xBE123C), deletedBackground: .init(rgb: 0xE11D48, alpha: 0.09)
        ),
        lanes: [0x0284C7, 0x16A34A, 0x4F46E5, 0xD97706],
        syntax: Syntax(keyword: .init(rgb: 0x0369A1), string: .init(rgb: 0xB45309), type: .init(rgb: 0x4338CA))
    )

    static let xcodeMidnight = Self(
        "Xcode Midnight", .dark,
        workspace: Workspace(
            window: .init(rgb: 0x0A0C14), titlebar: .init(rgb: 0x141724, alpha: 0.90),
            sidebar: .init(rgb: 0x121521, alpha: 0.88), history: .init(rgb: 0x0E111B),
            panel: .init(rgb: 0x131724), elevated: .init(rgb: 0x181D2D, alpha: 0.96),
            card: .init(rgb: 0x7D91FF, alpha: 0.04), input: .init(rgb: 0x06080F, alpha: 0.45),
            segmentActive: .init(rgb: 0x7D91FF, alpha: 0.16), divider: .init(rgb: 0x94A3FF, alpha: 0.09),
            subtle: .init(rgb: 0x94A3FF, alpha: 0.05), focus: .init(rgb: 0x38BDF8, alpha: 0.65),
            primary: .init(rgb: 0xF1F5FF), secondary: .init(rgb: 0xE2E8FF, alpha: 0.74),
            muted: .init(rgb: 0xB4C0EB, alpha: 0.44), accent: .init(rgb: 0x38BDF8),
            selection: .init(rgb: 0x38BDF8, alpha: 0.16), accentText: .init(rgb: 0x7DD3FC)
        ),
        status: Status(
            added: .init(rgb: 0x2DD4BF), addedBackground: .init(rgb: 0x2DD4BF, alpha: 0.10),
            modified: .init(rgb: 0xFBBF24), modifiedBackground: .init(rgb: 0xFBBF24, alpha: 0.10),
            deleted: .init(rgb: 0xF472B6), deletedBackground: .init(rgb: 0xF472B6, alpha: 0.11)
        ),
        lanes: [0x38BDF8, 0x2DD4BF, 0xC084FC, 0xF472B6],
        syntax: Syntax(keyword: .init(rgb: 0xF472B6), string: .init(rgb: 0xFDBA74), type: .init(rgb: 0x67E8F9))
    )

    static let notesWarmPaper = Self(
        "Notes Warm Paper", .light,
        workspace: Workspace(
            window: .init(rgb: 0xEAE6DF), titlebar: .init(rgb: 0xF8F5EF, alpha: 0.90),
            sidebar: .init(rgb: 0xF3EFE7, alpha: 0.88), history: .init(rgb: 0xFBF9F5),
            panel: .init(rgb: 0xF4F0E8), elevated: .init(rgb: 0xFDFBF7, alpha: 0.97),
            card: .init(rgb: 0x3C301E, alpha: 0.035), input: .init(rgb: 0x3C301E, alpha: 0.06),
            segmentActive: .init(rgb: 0xFFFFFF), divider: .init(rgb: 0x3C301E, alpha: 0.10),
            subtle: .init(rgb: 0x3C301E, alpha: 0.055), focus: .init(rgb: 0xD97706, alpha: 0.55),
            primary: .init(rgb: 0x231F1A), secondary: .init(rgb: 0x231F1A, alpha: 0.74),
            muted: .init(rgb: 0x231F1A, alpha: 0.46), accent: .init(rgb: 0xC26D1F),
            selection: .init(rgb: 0xC26D1F, alpha: 0.13), accentText: .init(rgb: 0x9A5212)
        ),
        status: Status(
            added: .init(rgb: 0x2E7D32), addedBackground: .init(rgb: 0x2E7D32, alpha: 0.09),
            modified: .init(rgb: 0xB45309), modifiedBackground: .init(rgb: 0xB45309, alpha: 0.10),
            deleted: .init(rgb: 0xC62828), deletedBackground: .init(rgb: 0xC62828, alpha: 0.09)
        ),
        lanes: [0x0284C7, 0x2E7D32, 0x7C3AED, 0xC26D1F],
        syntax: Syntax(keyword: .init(rgb: 0x9A3412), string: .init(rgb: 0x2E7D32), type: .init(rgb: 0x1D4ED8))
    )

    static let linearGraphite = Self(
        "Linear Graphite", .dark,
        workspace: Workspace(
            window: .init(rgb: 0x0B0B0C), titlebar: .init(rgb: 0x141416, alpha: 0.90),
            sidebar: .init(rgb: 0x121214, alpha: 0.88), history: .init(rgb: 0x101012),
            panel: .init(rgb: 0x151518), elevated: .init(rgb: 0x1A1A1E, alpha: 0.96),
            card: .init(rgb: 0xFFFFFF, alpha: 0.03), input: .init(rgb: 0x000000, alpha: 0.35),
            segmentActive: .init(rgb: 0xFFFFFF, alpha: 0.11), divider: .init(rgb: 0xFFFFFF, alpha: 0.07),
            subtle: .init(rgb: 0xFFFFFF, alpha: 0.04), focus: .init(rgb: 0x818CF8, alpha: 0.60),
            primary: .init(rgb: 0xF4F4F5), secondary: .init(rgb: 0xF4F4F5, alpha: 0.70),
            muted: .init(rgb: 0xF4F4F5, alpha: 0.40), accent: .init(rgb: 0x6366F1),
            selection: .init(rgb: 0x6366F1, alpha: 0.17), accentText: .init(rgb: 0xA5B4FC)
        ),
        status: Status(
            added: .init(rgb: 0x34D399), addedBackground: .init(rgb: 0x34D399, alpha: 0.09),
            modified: .init(rgb: 0xF59E0B), modifiedBackground: .init(rgb: 0xF59E0B, alpha: 0.10),
            deleted: .init(rgb: 0xF43F5E), deletedBackground: .init(rgb: 0xF43F5E, alpha: 0.10)
        ),
        lanes: [0x818CF8, 0x34D399, 0x38BDF8, 0xF59E0B],
        syntax: Syntax(keyword: .init(rgb: 0xA5B4FC), string: .init(rgb: 0x6EE7B7), type: .init(rgb: 0x93C5FD))
    )

    static let montereyDeepFrost = Self(
        "Monterey Deep Frost", .dark,
        workspace: Workspace(
            window: .init(rgb: 0x080E14), titlebar: .init(rgb: 0x101A24, alpha: 0.88),
            sidebar: .init(rgb: 0x0F1822, alpha: 0.86), history: .init(rgb: 0x0B131B),
            panel: .init(rgb: 0x101B26), elevated: .init(rgb: 0x14212E, alpha: 0.95),
            card: .init(rgb: 0x7DD3FC, alpha: 0.04), input: .init(rgb: 0x04090E, alpha: 0.42),
            segmentActive: .init(rgb: 0x7DD3FC, alpha: 0.15), divider: .init(rgb: 0xBAE6FD, alpha: 0.08),
            subtle: .init(rgb: 0xBAE6FD, alpha: 0.045), focus: .init(rgb: 0x38BDF8, alpha: 0.65),
            primary: .init(rgb: 0xF0F9FF), secondary: .init(rgb: 0xE0F2FE, alpha: 0.74),
            muted: .init(rgb: 0xBAE6FD, alpha: 0.44), accent: .init(rgb: 0x0EA5E9),
            selection: .init(rgb: 0x0EA5E9, alpha: 0.18), accentText: .init(rgb: 0x7DD3FC)
        ),
        status: Status(
            added: .init(rgb: 0x34D399), addedBackground: .init(rgb: 0x34D399, alpha: 0.10),
            modified: .init(rgb: 0xFBBF24), modifiedBackground: .init(rgb: 0xFBBF24, alpha: 0.10),
            deleted: .init(rgb: 0xFB7185), deletedBackground: .init(rgb: 0xFB7185, alpha: 0.10)
        ),
        lanes: [0x38BDF8, 0x2DD4BF, 0x818CF8, 0xFBBF24],
        syntax: Syntax(keyword: .init(rgb: 0x38BDF8), string: .init(rgb: 0xFDE68A), type: .init(rgb: 0x5EEAD4))
    )

    static let cupertinoOLED = Self(
        "Cupertino OLED Pitch", .dark,
        workspace: Workspace(
            window: .init(rgb: 0x000000), titlebar: .init(rgb: 0x0C0C0E, alpha: 0.92),
            sidebar: .init(rgb: 0x0A0A0C, alpha: 0.90), history: .init(rgb: 0x000000),
            panel: .init(rgb: 0x09090B), elevated: .init(rgb: 0x141417, alpha: 0.96),
            card: .init(rgb: 0xFFFFFF, alpha: 0.035), input: .init(rgb: 0xFFFFFF, alpha: 0.05),
            segmentActive: .init(rgb: 0xFFFFFF, alpha: 0.14), divider: .init(rgb: 0xFFFFFF, alpha: 0.08),
            subtle: .init(rgb: 0xFFFFFF, alpha: 0.045), focus: .init(rgb: 0x0A84FF, alpha: 0.70),
            primary: .init(rgb: 0xFFFFFF), secondary: .init(rgb: 0xFFFFFF, alpha: 0.74),
            muted: .init(rgb: 0xFFFFFF, alpha: 0.42), accent: .init(rgb: 0x0A84FF),
            selection: .init(rgb: 0x0A84FF, alpha: 0.20), accentText: .init(rgb: 0x64B5FF)
        ),
        status: Status(
            added: .init(rgb: 0x30D158), addedBackground: .init(rgb: 0x30D158, alpha: 0.11),
            modified: .init(rgb: 0xFFD60A), modifiedBackground: .init(rgb: 0xFFD60A, alpha: 0.11),
            deleted: .init(rgb: 0xFF453A), deletedBackground: .init(rgb: 0xFF453A, alpha: 0.12)
        ),
        lanes: [0x64D2FF, 0x30D158, 0xBF5AF2, 0xFFD60A],
        syntax: Syntax(keyword: .init(rgb: 0x64D2FF), string: .init(rgb: 0xFFD60A), type: .init(rgb: 0xBF5AF2))
    )

    static let sageBotanical = Self(
        "Sage Botanical", .dark,
        workspace: Workspace(
            window: .init(rgb: 0x090D0B), titlebar: .init(rgb: 0x131A16, alpha: 0.90),
            sidebar: .init(rgb: 0x121815, alpha: 0.88), history: .init(rgb: 0x0D120F),
            panel: .init(rgb: 0x121915), elevated: .init(rgb: 0x17201B, alpha: 0.95),
            card: .init(rgb: 0x6EE7B7, alpha: 0.035), input: .init(rgb: 0x050806, alpha: 0.38),
            segmentActive: .init(rgb: 0x6EE7B7, alpha: 0.14), divider: .init(rgb: 0xA7F3D0, alpha: 0.08),
            subtle: .init(rgb: 0xA7F3D0, alpha: 0.04), focus: .init(rgb: 0x34D399, alpha: 0.60),
            primary: .init(rgb: 0xECFDF5), secondary: .init(rgb: 0xECFDF5, alpha: 0.72),
            muted: .init(rgb: 0xA7F3D0, alpha: 0.42), accent: .init(rgb: 0x10B981),
            selection: .init(rgb: 0x10B981, alpha: 0.17), accentText: .init(rgb: 0x6EE7B7)
        ),
        status: Status(
            added: .init(rgb: 0x34D399), addedBackground: .init(rgb: 0x34D399, alpha: 0.10),
            modified: .init(rgb: 0xFBBF24), modifiedBackground: .init(rgb: 0xFBBF24, alpha: 0.10),
            deleted: .init(rgb: 0xFB7185), deletedBackground: .init(rgb: 0xFB7185, alpha: 0.10)
        ),
        lanes: [0x34D399, 0x38BDF8, 0xA7F3D0, 0xFBBF24],
        syntax: Syntax(keyword: .init(rgb: 0x6EE7B7), string: .init(rgb: 0xFDE68A), type: .init(rgb: 0x7DD3FC))
    )

    static let roseQuartzDusk = Self(
        "Rose Quartz Dusk", .dark,
        workspace: Workspace(
            window: .init(rgb: 0x0E0A0D), titlebar: .init(rgb: 0x1B1419, alpha: 0.90),
            sidebar: .init(rgb: 0x191317, alpha: 0.88), history: .init(rgb: 0x130E12),
            panel: .init(rgb: 0x191318), elevated: .init(rgb: 0x21191F, alpha: 0.95),
            card: .init(rgb: 0xFFB4D2, alpha: 0.035), input: .init(rgb: 0x080507, alpha: 0.38),
            segmentActive: .init(rgb: 0xFFB4D2, alpha: 0.14), divider: .init(rgb: 0xFFD2E6, alpha: 0.08),
            subtle: .init(rgb: 0xFFD2E6, alpha: 0.04), focus: .init(rgb: 0xFF375F, alpha: 0.60),
            primary: .init(rgb: 0xFDF2F8), secondary: .init(rgb: 0xFDF2F8, alpha: 0.72),
            muted: .init(rgb: 0xFBCFE8, alpha: 0.42), accent: .init(rgb: 0xFF375F),
            selection: .init(rgb: 0xFF375F, alpha: 0.17), accentText: .init(rgb: 0xFF859D)
        ),
        status: Status(
            added: .init(rgb: 0x34D399), addedBackground: .init(rgb: 0x34D399, alpha: 0.09),
            modified: .init(rgb: 0xFBBF24), modifiedBackground: .init(rgb: 0xFBBF24, alpha: 0.10),
            deleted: .init(rgb: 0xFF453A), deletedBackground: .init(rgb: 0xFF453A, alpha: 0.11)
        ),
        lanes: [0xFB7185, 0x34D399, 0xC084FC, 0xFBBF24],
        syntax: Syntax(keyword: .init(rgb: 0xF472B6), string: .init(rgb: 0xFCD34D), type: .init(rgb: 0xC4B5FD))
    )

    static let highContrast = Self(
        "High-Contrast Accessibility", .dark,
        workspace: Workspace(
            window: .init(rgb: 0x050608), titlebar: .init(rgb: 0x111318),
            sidebar: .init(rgb: 0x0E1015), history: .init(rgb: 0x08090C),
            panel: .init(rgb: 0x111318), elevated: .init(rgb: 0x181B22),
            card: .init(rgb: 0xFFFFFF, alpha: 0.06), input: .init(rgb: 0x050608),
            segmentActive: .init(rgb: 0xFFFFFF, alpha: 0.20), divider: .init(rgb: 0xFFFFFF, alpha: 0.22),
            subtle: .init(rgb: 0xFFFFFF, alpha: 0.12), focus: .init(rgb: 0x409CFF),
            primary: .init(rgb: 0xFFFFFF), secondary: .init(rgb: 0xFFFFFF, alpha: 0.88),
            muted: .init(rgb: 0xFFFFFF, alpha: 0.65), accent: .init(rgb: 0x409CFF),
            selection: .init(rgb: 0x409CFF, alpha: 0.26), accentText: .init(rgb: 0x99C9FF)
        ),
        status: Status(
            added: .init(rgb: 0x32D74B), addedBackground: .init(rgb: 0x32D74B, alpha: 0.16),
            modified: .init(rgb: 0xFFD60A), modifiedBackground: .init(rgb: 0xFFD60A, alpha: 0.18),
            deleted: .init(rgb: 0xFF6961), deletedBackground: .init(rgb: 0xFF6961, alpha: 0.18)
        ),
        lanes: [0x409CFF, 0x32D74B, 0xDA8FFF, 0xFFD60A],
        syntax: Syntax(keyword: .init(rgb: 0x70B8FF), string: .init(rgb: 0xFFE047), type: .init(rgb: 0xE0A3FF))
    )
}

// The conversation canvas uses the newer Sequoia Graphite surfaces.
extension AppTheme {
    var conversation: ThemePalette.Workspace {
        guard self == .sequoiaObsidian else { return workspace }
        return ThemePalette.Workspace(
            window: workspace.window, titlebar: workspace.titlebar, sidebar: workspace.sidebar,
            history: Color(rgb: 0x111317), panel: Color(rgb: 0x181B20), elevated: Color(rgb: 0x1E2229, alpha: 0.96),
            card: .white.opacity(0.035), input: .black.opacity(0.30), segmentActive: workspace.segmentActive,
            divider: .white.opacity(0.07), subtle: .white.opacity(0.045), focus: workspace.focus,
            primary: workspace.primary, secondary: workspace.secondary, muted: Color(rgb: 0xF5F5F7, alpha: 0.42),
            accent: workspace.accent, selection: workspace.selection, accentText: workspace.accentText
        )
    }

    var conversationKeyword: Color { self == .sequoiaObsidian ? Color(rgb: 0x38BDF8) : syntax.keyword }
    var conversationString: Color { self == .sequoiaObsidian ? Color(rgb: 0xFBBF24) : syntax.string }

    var conversationAddition: Color {
        self == .sequoiaObsidian ? Color(rgb: 0x10B981, alpha: 0.10) : patch.added
    }
}
