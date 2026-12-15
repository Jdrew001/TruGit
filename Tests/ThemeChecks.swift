import SwiftUI

// swiftc -swift-version 6 TruGit/App/AppTheme.swift TruGit/Changes/CodeHighlighting.swift Tests/ThemeChecks.swift -o .build/ThemeChecks && .build/ThemeChecks
@main
enum ThemeChecks {
    static func main() {
        let name = "TruGit.ThemeChecks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let key = AppTheme.preferenceKey

        precondition(AppTheme.allCases.count == 10)
        precondition(AppTheme.defaultTheme.rawValue == "sequoia-obsidian")
        AppTheme.migratePreference(in: defaults)
        precondition(defaults.object(forKey: key) == nil)
        for id in ["trugit", "cyberpunk2077", "unknown"] {
            defaults.set(id, forKey: key)
            AppTheme.migratePreference(in: defaults)
            precondition(defaults.string(forKey: key) == "sequoia-obsidian")
        }

        for theme in AppTheme.allCases {
            defaults.set(theme.rawValue, forKey: key)
            AppTheme.migratePreference(in: defaults)
            precondition(defaults.string(forKey: key) == theme.rawValue)
            precondition((theme.colorScheme == .light) == [.sonomaDaylight, .notesWarmPaper].contains(theme))
            precondition(theme.branches.lanes.count == 4)

            let syntax = CodeHighlighting(path: "example.swift", theme: theme)
            let code = syntax.highlight("let x: String = \"test\"")
            let colors = code.runs.compactMap { $0.foregroundColor }
            precondition(colors == [theme.syntax.keyword, theme.syntax.type, theme.syntax.string], "\(theme.title) \(colors)")
        }
        print("Theme checks passed")
    }
}
