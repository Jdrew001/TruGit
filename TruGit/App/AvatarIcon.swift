import AppKit
import SwiftUI

// Original 36 × 36 SVG paths from the TruGit macOS prototype, in picker order.
// Resolve its paint tokens against the active native theme.
enum AvatarIcon: String, CaseIterable, Identifiable, Sendable {
    case swiftFox = "swift-fox"
    case octoMerge = "octo-merge"
    case redPanda = "red-panda"
    case snowyOwl = "snowy-owl"
    case shibaDev = "shiba-dev"
    case tuxPenguin = "tux-penguin"
    case macintoshCub = "macintosh-cub"
    case astroCat = "astro-cat"
    case bonsaiNode = "bonsai-node"
    case chameleonUi = "chameleon-ui"
    case falconBuild = "falcon-build"
    case axolotlAsync = "axolotl-async"
    case beaverBuilder = "beaver-builder"
    case badgerOps = "badger-ops"
    case koalaCloud = "koala-cloud"
    case devinSpark = "devin-spark"
    case copilotVisor = "copilot-visor"
    case codexMecha = "codex-mecha"
    case ciBot = "ci-bot"
    case qaSentinel = "qa-sentinel"

    var id: String { rawValue }
    var name: String {
        switch self {
        case .swiftFox: "Swift Fox"
        case .octoMerge: "Octo Merge"
        case .redPanda: "Red Panda"
        case .snowyOwl: "Snowy Owl"
        case .shibaDev: "Shiba Dev"
        case .tuxPenguin: "Tux Penguin"
        case .macintoshCub: "Macintosh Cub"
        case .astroCat: "Astro Cat"
        case .bonsaiNode: "Bonsai Node"
        case .chameleonUi: "Chameleon UI"
        case .falconBuild: "Falcon Build"
        case .axolotlAsync: "Axolotl Async"
        case .beaverBuilder: "Beaver Builder"
        case .badgerOps: "Badger Ops"
        case .koalaCloud: "Koala Cloud"
        case .devinSpark: "Devin Spark"
        case .copilotVisor: "Copilot Visor"
        case .codexMecha: "Codex Mecha"
        case .ciBot: "CI Bot"
        case .qaSentinel: "QA Sentinel"
        }
    }

    var category: String {
        switch self {
        case .macintoshCub, .bonsaiNode: "Apple Heritage"
        case .devinSpark, .copilotVisor, .codexMecha, .ciBot, .qaSentinel: "AI Agents & Bots"
        default: "Developer Mascots"
        }
    }

    @MainActor private static let cache = NSCache<NSString, NSImage>()

    @MainActor func image(in theme: AppTheme) -> NSImage {
        let key = "\(theme.rawValue)/\(rawValue)" as NSString
        if let cached = Self.cache.object(forKey: key) { return cached }
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 36" width="36" height="36" fill="none">
        \(artwork(in: theme))
        </svg>
        """
        guard let image = NSImage(data: Data(svg.utf8)) else {
            assertionFailure("Could not decode avatar \(rawValue)")
            return NSImage(size: NSSize(width: 36, height: 36))
        }
        Self.cache.setObject(image, forKey: key)
        return image
    }

    private func artwork(in theme: AppTheme) -> String {
        let workspace = theme.workspace
        let lanes = theme.branches.lanes
        func paint(_ attribute: String, _ color: NSColor, _ opacity: CGFloat = 1) -> String {
            let rgb = color.usingColorSpace(.sRGB) ?? color
            let hex = String(format: "#%02X%02X%02X", Int((rgb.redComponent * 255).rounded()),
                             Int((rgb.greenComponent * 255).rounded()), Int((rgb.blueComponent * 255).rounded()))
            return "\(attribute)=\"\(hex)\" \(attribute)-opacity=\"\(opacity * rgb.alphaComponent)\""
        }
        switch self {
        case .swiftFox:
            return """
            <path d="M7.5 18.5C7.5 11.8 12.2 7.5 18 7.5C23.8 7.5 28.5 11.8 28.5 18.5" \(paint("stroke", NSColor(workspace.secondary))) stroke-width="1.8" stroke-linecap="round"/>
            <path d="M10.5 10.5L14.5 15.2H21.5L25.5 10.5L26.5 20.5L18 28.5L9.5 20.5L10.5 10.5Z" \(paint("fill", NSColor(workspace.accent), 0.45)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4" stroke-linejoin="round"/>
            <path d="M10 20.2L15 21.5L18 28L21 21.5L26 20.2L18 28.5L10 20.2Z" \(paint("fill", NSColor(workspace.primary), 0.22))/>
            <rect x="6" y="16" width="3.2" height="6.5" rx="1.6" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", lanes[0])) stroke-width="1.3"/>
            <rect x="26.8" y="16" width="3.2" height="6.5" rx="1.6" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", lanes[0])) stroke-width="1.3"/>
            <circle cx="14.5" cy="19" r="1.3" \(paint("fill", NSColor(workspace.primary)))/>
            <circle cx="21.5" cy="19" r="1.3" \(paint("fill", NSColor(workspace.primary)))/>
            <path d="M16.6 23.2L18 24.8L19.4 23.2Z" \(paint("fill", lanes[3]))/>
            """
        case .octoMerge:
            return """
            <path d="M12.5 21C9.5 22.5 8 25.5 10 27.5M15 22.5C13.5 25 13.5 27.5 15.5 28.5M21 22.5C22.5 25 22.5 27.5 20.5 28.5M23.5 21C26.5 22.5 28 25.5 26 27.5" \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.6" stroke-linecap="round"/>
            <path d="M11 16.5C11 11.8 14.1 8.5 18 8.5C21.9 8.5 25 11.8 25 16.5C25 19.8 22.6 22 18 22C13.4 22 11 19.8 11 16.5Z" \(paint("fill", lanes[2], 0.45)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4"/>
            <circle cx="15.3" cy="16.8" r="1.35" \(paint("fill", NSColor(workspace.primary)))/>
            <circle cx="20.7" cy="16.8" r="1.35" \(paint("fill", NSColor(workspace.primary)))/>
            <circle cx="9.8" cy="27.3" r="1.8" \(paint("fill", NSColor(theme.patch.addition)))/>
            <circle cx="26.2" cy="27.3" r="1.8" \(paint("fill", lanes[0]))/>
            """
        case .redPanda:
            return """
            <path d="M23.5 26.5C27.5 26.5 29.5 23.5 28.5 20.5" \(paint("stroke", lanes[3])) stroke-width="2.4" stroke-linecap="round" stroke-dasharray="2.5 2"/>
            <circle cx="10.5" cy="12" r="3" \(paint("fill", NSColor(workspace.accent), 0.55)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.3"/>
            <circle cx="25.5" cy="12" r="3" \(paint("fill", NSColor(workspace.accent), 0.55)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.3"/>
            <ellipse cx="18" cy="18.5" rx="8.5" ry="7.2" \(paint("fill", NSColor(workspace.accent), 0.35)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4"/>
            <circle cx="14.5" cy="18.6" r="2.7" \(paint("stroke", NSColor(workspace.primary))) stroke-width="1.25" \(paint("fill", NSColor(workspace.elevated), 0.45))/>
            <circle cx="21.5" cy="18.6" r="2.7" \(paint("stroke", NSColor(workspace.primary))) stroke-width="1.25" \(paint("fill", NSColor(workspace.elevated), 0.45))/>
            <line x1="17.2" y1="18.6" x2="18.8" y2="18.6" \(paint("stroke", NSColor(workspace.primary))) stroke-width="1.25"/>
            <circle cx="14.5" cy="18.6" r="1" \(paint("fill", NSColor(workspace.primary)))/>
            <circle cx="21.5" cy="18.6" r="1" \(paint("fill", NSColor(workspace.primary)))/>
            <ellipse cx="18" cy="22.2" rx="2.6" ry="1.8" \(paint("fill", NSColor(workspace.primary), 0.3))/>
            <circle cx="18" cy="21.6" r="1" \(paint("fill", NSColor(workspace.primary)))/>
            """
        case .snowyOwl:
            return """
            <path d="M11 14C11 10 14 8 18 8C22 8 25 10 25 14L26.5 23.5C26.5 26.5 22.8 28.5 18 28.5C13.2 28.5 9.5 26.5 9.5 23.5L11 14Z" \(paint("fill", NSColor(workspace.primary), 0.14)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4"/>
            <path d="M11.5 12L15.5 14.2M24.5 12L20.5 14.2" \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.5" stroke-linecap="round"/>
            <rect x="11.5" y="14.5" width="13" height="5.2" rx="2.6" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", lanes[0])) stroke-width="1.4"/>
            <circle cx="15" cy="17.1" r="1.35" \(paint("fill", lanes[0]))/>
            <circle cx="21" cy="17.1" r="1.35" \(paint("fill", lanes[0]))/>
            <polygon points="18,19.8 19.6,22.2 18,23.5 16.4,22.2" \(paint("fill", lanes[3]))/>
            """
        case .shibaDev:
            return """
            <polygon points="10.5,14 11.5,8.5 15.5,12" \(paint("fill", lanes[3], 0.5)) \(paint("stroke", lanes[3])) stroke-width="1.3" stroke-linejoin="round"/>
            <polygon points="25.5,14 24.5,8.5 20.5,12" \(paint("fill", lanes[3], 0.5)) \(paint("stroke", lanes[3])) stroke-width="1.3" stroke-linejoin="round"/>
            <circle cx="18" cy="19" r="8" \(paint("fill", lanes[3], 0.28)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4"/>
            <path d="M10.5 15.5C11.2 11.2 14.2 9.2 18 9.2C21.8 9.2 24.8 11.2 25.5 15.5H10.5Z" \(paint("fill", NSColor(workspace.accent), 0.7)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.3"/>
            <line x1="14.5" y1="10" x2="14" y2="15" \(paint("stroke", NSColor(workspace.primary), 0.3)) stroke-width="1.1"/>
            <line x1="18" y1="9.5" x2="18" y2="15" \(paint("stroke", NSColor(workspace.primary), 0.3)) stroke-width="1.1"/>
            <line x1="21.5" y1="10" x2="22" y2="15" \(paint("stroke", NSColor(workspace.primary), 0.3)) stroke-width="1.1"/>
            <path d="M13.5 19C14.2 18.1 15.3 18.1 16 19" \(paint("stroke", NSColor(workspace.primary))) stroke-width="1.5" stroke-linecap="round"/>
            <path d="M20 19C20.7 18.1 21.8 18.1 22.5 19" \(paint("stroke", NSColor(workspace.primary))) stroke-width="1.5" stroke-linecap="round"/>
            <ellipse cx="18" cy="22.4" rx="3" ry="2.1" \(paint("fill", NSColor(workspace.primary), 0.28))/>
            <circle cx="18" cy="21.6" r="1.1" \(paint("fill", NSColor(workspace.primary)))/>
            """
        case .tuxPenguin:
            return """
            <path d="M11.5 16C11.5 11.2 14.3 8.5 18 8.5C21.7 8.5 24.5 11.2 24.5 16L25.8 25.5C25.8 27.2 22.4 28.2 18 28.2C13.6 28.2 10.2 27.2 10.2 25.5L11.5 16Z" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4"/>
            <ellipse cx="18" cy="22.2" rx="4.6" ry="5" \(paint("fill", NSColor(workspace.primary), 0.18))/>
            <circle cx="15.5" cy="14.2" r="1.2" \(paint("fill", NSColor(workspace.primary)))/>
            <circle cx="20.5" cy="14.2" r="1.2" \(paint("fill", NSColor(workspace.primary)))/>
            <polygon points="16.2,16.2 19.8,16.2 18,18.4" \(paint("fill", lanes[3]))/>
            <rect x="12" y="18.6" width="12" height="2.6" rx="1.3" \(paint("fill", NSColor(workspace.accent)))/>
            <path d="M21 20.8V25.5" \(paint("stroke", NSColor(workspace.accent))) stroke-width="2.4" stroke-linecap="round"/>
            """
        case .macintoshCub:
            return """
            <rect x="9.5" y="7.5" width="17" height="21" rx="3.2" \(paint("fill", NSColor(workspace.primary), 0.14)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.5"/>
            <rect x="12" y="10.2" width="12" height="9.5" rx="2" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", lanes[0])) stroke-width="1.3"/>
            <circle cx="15.6" cy="13.8" r="1" \(paint("fill", lanes[0]))/>
            <circle cx="20.4" cy="13.8" r="1" \(paint("fill", lanes[0]))/>
            <path d="M15.4 16.4C16.5 17.6 19.5 17.6 20.6 16.4" \(paint("stroke", NSColor(theme.patch.addition))) stroke-width="1.4" stroke-linecap="round"/>
            <line x1="18.5" y1="23.2" x2="23.5" y2="23.2" \(paint("stroke", NSColor(workspace.secondary))) stroke-width="1.4" stroke-linecap="round"/>
            <circle cx="13.5" cy="23.2" r="1.2" \(paint("fill", NSColor(theme.patch.addition)))/>
            """
        case .astroCat:
            return """
            <circle cx="18" cy="18" r="10.2" \(paint("fill", lanes[0], 0.12)) \(paint("stroke", lanes[0])) stroke-width="1.5"/>
            <path d="M11.5 12.2C13.3 10.2 15.8 9.4 18.5 9.5" \(paint("stroke", NSColor(workspace.primary), 0.65)) stroke-width="1.4" stroke-linecap="round"/>
            <path d="M12.5 12.5L15 15.2H21L23.5 12.5L24.2 19.5C24.2 22.8 21.4 24.8 18 24.8C14.6 24.8 11.8 22.8 11.8 19.5L12.5 12.5Z" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.3" stroke-linejoin="round"/>
            <circle cx="15.3" cy="19" r="1.3" \(paint("fill", NSColor(theme.patch.addition)))/>
            <circle cx="20.7" cy="19" r="1.3" \(paint("fill", NSColor(theme.patch.addition)))/>
            <path d="M10.5 20.5H12.5M23.5 20.5H25.5" \(paint("stroke", NSColor(workspace.muted))) stroke-width="1.1" stroke-linecap="round"/>
            """
        case .bonsaiNode:
            return """
            <path d="M12 23.5H24L22.5 27.8H13.5L12 23.5Z" \(paint("fill", NSColor(workspace.accent), 0.45)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4" stroke-linejoin="round"/>
            <path d="M18 23.5C18 20.5 15.5 19.5 15.5 17C15.5 15 18.5 14.5 18.5 12M16.5 17.5L12.5 15.5M18 15L22.5 13.5" \(paint("stroke", NSColor(workspace.secondary))) stroke-width="1.7" stroke-linecap="round"/>
            <circle cx="18.5" cy="10.5" r="2.6" \(paint("fill", NSColor(theme.patch.addition), 0.85))/>
            <circle cx="12" cy="14.8" r="2.2" \(paint("fill", lanes[0], 0.85))/>
            <circle cx="23.5" cy="13" r="2.3" \(paint("fill", lanes[1], 0.85))/>
            """
        case .chameleonUi:
            return """
            <path d="M23.5 23.5C26.5 23.5 27.5 20.5 25.5 19C24 18 22.8 19.5 23.8 20.8" \(paint("stroke", lanes[2])) stroke-width="1.8" stroke-linecap="round"/>
            <path d="M10.5 17.5C11 12.2 15.2 9.5 20 10.5C23.5 11.2 25.5 14.5 24.5 18.5C23.8 21.2 20.5 22.5 16.5 22.2L11 21.5C9.8 21.2 9.8 19 10.5 17.5Z" \(paint("fill", NSColor(theme.patch.addition), 0.3)) \(paint("stroke", NSColor(theme.patch.addition))) stroke-width="1.4"/>
            <circle cx="14.5" cy="16.2" r="2.5" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", lanes[0])) stroke-width="1.4"/>
            <circle cx="14.5" cy="16.2" r="1" \(paint("fill", lanes[0]))/>
            <circle cx="13" cy="26" r="1.4" \(paint("fill", NSColor(workspace.accent)))/>
            <circle cx="17.5" cy="26" r="1.4" \(paint("fill", lanes[3]))/>
            <circle cx="22" cy="26" r="1.4" \(paint("fill", lanes[2]))/>
            """
        case .falconBuild:
            return """
            <path d="M7.5 14.5L14 17.5L18 11L22 17.5L28.5 14.5L24.5 23.5L18 27.5L11.5 23.5L7.5 14.5Z" \(paint("fill", lanes[0], 0.28)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4" stroke-linejoin="round"/>
            <path d="M13.5 17.5L16.5 19M22.5 17.5L19.5 19" \(paint("stroke", lanes[0])) stroke-width="1.7" stroke-linecap="round"/>
            <polygon points="18,19.8 20,22.8 18,24.8 16,22.8" \(paint("fill", lanes[3]))/>
            """
        case .axolotlAsync:
            return """
            <path d="M10.5 13.5L7.2 11.5M10 17L6.5 16.5M10.5 20.5L7.5 22.5M25.5 13.5L28.8 11.5M26 17L29.5 16.5M25.5 20.5L28.5 22.5" \(paint("stroke", lanes[2])) stroke-width="1.7" stroke-linecap="round"/>
            <rect x="10.5" y="11.5" width="15" height="13.5" rx="6.75" \(paint("fill", lanes[2], 0.32)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4"/>
            <circle cx="14.5" cy="18" r="1.35" \(paint("fill", NSColor(workspace.primary)))/>
            <circle cx="21.5" cy="18" r="1.35" \(paint("fill", NSColor(workspace.primary)))/>
            <path d="M16 21C17 22.1 19 22.1 20 21" \(paint("stroke", NSColor(workspace.primary))) stroke-width="1.4" stroke-linecap="round"/>
            """
        case .beaverBuilder:
            return """
            <ellipse cx="18" cy="19.5" rx="7.8" ry="6.8" \(paint("fill", lanes[3], 0.28)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4"/>
            <path d="M11 15C11.5 10.8 14.3 8.8 18 8.8C21.7 8.8 24.5 10.8 25 15H11Z" \(paint("fill", lanes[3], 0.85)) \(paint("stroke", NSColor(workspace.primary), 0.4)) stroke-width="1.2"/>
            <line x1="9.5" y1="15" x2="26.5" y2="15" \(paint("stroke", lanes[3])) stroke-width="2" stroke-linecap="round"/>
            <circle cx="15" cy="18.2" r="1.2" \(paint("fill", NSColor(workspace.primary)))/>
            <circle cx="21" cy="18.2" r="1.2" \(paint("fill", NSColor(workspace.primary)))/>
            <rect x="16.3" y="22" width="1.6" height="2.6" rx="0.4" \(paint("fill", NSColor(workspace.primary)))/>
            <rect x="18.1" y="22" width="1.6" height="2.6" rx="0.4" \(paint("fill", NSColor(workspace.primary)))/>
            """
        case .badgerOps:
            return """
            <path d="M11 12.5C11 10 14 8.5 18 8.5C22 8.5 25 10 25 12.5L26 21C26 24.5 22.4 27 18 27C13.6 27 10 24.5 10 21L11 12.5Z" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4"/>
            <path d="M14 9.5L13.5 24M22 9.5L22.5 24" \(paint("stroke", NSColor(workspace.primary), 0.35)) stroke-width="2" stroke-linecap="round"/>
            <rect x="11" y="15" width="14" height="4.6" rx="2.3" \(paint("fill", NSColor(theme.patch.added))) \(paint("stroke", NSColor(theme.patch.addition))) stroke-width="1.4"/>
            <line x1="13.5" y1="17.3" x2="22.5" y2="17.3" \(paint("stroke", NSColor(theme.patch.addition))) stroke-width="1.5" stroke-linecap="round"/>
            """
        case .koalaCloud:
            return """
            <circle cx="10.2" cy="14.5" r="3.8" \(paint("fill", NSColor(workspace.secondary), 0.25)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.3"/>
            <circle cx="25.8" cy="14.5" r="3.8" \(paint("fill", NSColor(workspace.secondary), 0.25)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.3"/>
            <circle cx="18" cy="19" r="7.5" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4"/>
            <circle cx="14.8" cy="18" r="1.2" \(paint("fill", NSColor(workspace.primary)))/>
            <circle cx="21.2" cy="18" r="1.2" \(paint("fill", NSColor(workspace.primary)))/>
            <ellipse cx="18" cy="20.8" rx="1.8" ry="2.4" \(paint("fill", NSColor(workspace.accentText)))/>
            <line x1="10.8" y1="16.2" x2="10.8" y2="19.5" \(paint("stroke", lanes[0])) stroke-width="1.6" stroke-linecap="round"/>
            <line x1="25.2" y1="16.2" x2="25.2" y2="19.5" \(paint("stroke", lanes[0])) stroke-width="1.6" stroke-linecap="round"/>
            """
        case .devinSpark:
            return """
            <line x1="18" y1="6.5" x2="18" y2="10.2" \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.5" stroke-linecap="round"/>
            <circle cx="18" cy="6.2" r="1.6" \(paint("fill", NSColor(theme.patch.addition)))/>
            <rect x="9.5" y="10.2" width="17" height="14.5" rx="6.5" \(paint("fill", NSColor(workspace.accent), 0.28)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.5"/>
            <rect x="12" y="13" width="12" height="8.8" rx="4" \(paint("fill", NSColor(workspace.elevated)))/>
            <circle cx="15.3" cy="16.8" r="1.35" \(paint("fill", lanes[0]))/>
            <circle cx="20.7" cy="16.8" r="1.35" \(paint("fill", lanes[0]))/>
            <path d="M16.2 19.3C17.1 20.2 18.9 20.2 19.8 19.3" \(paint("stroke", lanes[0])) stroke-width="1.4" stroke-linecap="round"/>
            <rect x="13.5" y="25.8" width="9" height="2.4" rx="1.2" \(paint("fill", NSColor(workspace.accent), 0.6))/>
            """
        case .copilotVisor:
            return """
            <rect x="7" y="15" width="2.5" height="6" rx="1.25" \(paint("fill", lanes[0]))/>
            <rect x="26.5" y="15" width="2.5" height="6" rx="1.25" \(paint("fill", lanes[0]))/>
            <rect x="9.5" y="10.5" width="17" height="15" rx="7.5" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.5"/>
            <path d="M13.5 17C14.3 15.6 15.7 15.6 16.5 17" \(paint("stroke", NSColor(theme.patch.addition))) stroke-width="1.7" stroke-linecap="round"/>
            <path d="M19.5 17C20.3 15.6 21.7 15.6 22.5 17" \(paint("stroke", NSColor(theme.patch.addition))) stroke-width="1.7" stroke-linecap="round"/>
            <path d="M15.8 20.4C17 21.6 19 21.6 20.2 20.4" \(paint("stroke", lanes[0])) stroke-width="1.5" stroke-linecap="round"/>
            """
        case .codexMecha:
            return """
            <path d="M10.5 9.5L14.5 13.5H21.5L25.5 9.5L26 20L18 27L10 20L10.5 9.5Z" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.5" stroke-linejoin="round"/>
            <polygon points="12.5,17 16.8,18.2 13.5,19.8" \(paint("fill", lanes[3]))/>
            <polygon points="23.5,17 19.2,18.2 22.5,19.8" \(paint("fill", lanes[3]))/>
            <line x1="16" y1="22.8" x2="20" y2="22.8" \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4" stroke-linecap="round"/>
            """
        case .ciBot:
            return """
            <line x1="18" y1="6.5" x2="18" y2="9.5" \(paint("stroke", NSColor(workspace.secondary))) stroke-width="1.5" stroke-linecap="round"/>
            <circle cx="18" cy="6.2" r="1.4" \(paint("fill", lanes[0]))/>
            <rect x="10.5" y="9.5" width="15" height="10.5" rx="3" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.4"/>
            <circle cx="15" cy="14.5" r="1.5" \(paint("stroke", lanes[0])) stroke-width="1.4"/>
            <circle cx="21" cy="14.5" r="1.5" \(paint("stroke", lanes[0])) stroke-width="1.4"/>
            <rect x="12" y="21.5" width="12" height="7" rx="2.2" \(paint("fill", NSColor(workspace.accent), 0.3)) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.3"/>
            <path d="M16 25L17.5 26.4L20.3 23.8" \(paint("stroke", NSColor(theme.patch.addition))) stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
            """
        case .qaSentinel:
            return """
            <path d="M7.5 16.5C6.8 18 6.8 20 7.5 21.5M28.5 16.5C29.2 18 29.2 20 28.5 21.5" \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.6" stroke-linecap="round"/>
            <circle cx="18" cy="18" r="9" \(paint("fill", NSColor(workspace.elevated))) \(paint("stroke", NSColor(workspace.accentText))) stroke-width="1.5"/>
            <circle cx="18" cy="18" r="4.8" \(paint("fill", NSColor(theme.patch.added))) \(paint("stroke", NSColor(theme.patch.addition))) stroke-width="1.5"/>
            <circle cx="18" cy="18" r="2.1" \(paint("fill", NSColor(theme.patch.addition)))/>
            <circle cx="16.8" cy="16.8" r="0.8" \(paint("fill", NSColor(workspace.primary)))/>
            """
        }
    }
}
