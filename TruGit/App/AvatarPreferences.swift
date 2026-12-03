import Foundation
import Observation

enum AvatarPreset: String, CaseIterable, Codable, Identifiable {
    case panther, sentinel, moonwalker, nightshift, circuitFox
    case deadSignal, nightMoth, specter, kaiju, shortwave
    case staticCrow, deepCurrent, blacktopBison, glassViper, ironbloom
    case lastLight, shutter, faultline, dustDevil, lastGrain

    var id: String { rawValue }
    var assetName: String { "Avatar-\(rawValue)" }

    var title: String {
        switch self {
        case .panther: "Panther"
        case .sentinel: "Sentinel"
        case .moonwalker: "Moonwalker"
        case .nightshift: "Nightshift"
        case .circuitFox: "Circuit Fox"
        case .deadSignal: "Dead Signal"
        case .nightMoth: "Night Moth"
        case .specter: "Specter"
        case .kaiju: "Kaiju"
        case .shortwave: "Shortwave"
        case .staticCrow: "Static Crow"
        case .deepCurrent: "Deep Current"
        case .blacktopBison: "Blacktop Bison"
        case .glassViper: "Glass Viper"
        case .ironbloom: "Ironbloom"
        case .lastLight: "Last Light"
        case .shutter: "Shutter"
        case .faultline: "Faultline"
        case .dustDevil: "Dust Devil"
        case .lastGrain: "Last Grain"
        }
    }
}

struct AvatarIdentity: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let detail: String?

    var nameInitials: String {
        let words = name.split(whereSeparator: \.isWhitespace)
        guard let first = words.first?.first else { return "" }
        guard words.count > 1, let last = words.last?.first else {
            return String(first).uppercased()
        }

        return (String(first) + String(last)).uppercased()
    }

    static func github(_ login: String) -> Self {
        Self(id: "github:" + normalize(login), name: login, detail: "GitHub")
    }

    static func commit(name: String, email: String) -> Self {
        let address = normalize(email)
        let id: String
        if let user = githubLogin(from: address) {
            id = github(user).id
        } else {
            id = address.isEmpty ? "git-name:" + normalize(name) : "git:" + address
        }
        return Self(id: id, name: name, detail: email.isEmpty ? nil : email)
    }

    static func configuredGitAuthor(in root: URL) async -> Self? {
        guard let data = try? await GitRepository.git(["var", "GIT_AUTHOR_IDENT"], in: root) else { return nil }
        let identity = String(decoding: data, as: UTF8.self)
        guard let opening = identity.lastIndex(of: "<"),
              let closing = identity[opening...].firstIndex(of: ">") else { return nil }
        let name = identity[..<opening].trimmingCharacters(in: .whitespacesAndNewlines)
        let email = String(identity[identity.index(after: opening)..<closing])
        return .commit(name: name, email: email)
    }

    private static func githubLogin(from email: String) -> String? {
        let suffix = "@users.noreply.github.com"
        guard email.hasSuffix(suffix) else { return nil }
        let localPart = email.dropLast(suffix.count)
        let login = localPart.split(separator: "+", maxSplits: 1).last
        return login.map(String.init)
    }

    private static func normalize(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

enum AvatarTarget: Identifiable {
    case me
    case author(AvatarIdentity)

    var id: String {
        switch self {
        case .me: "my-avatar"
        case .author(let author): author.id
        }
    }

    var title: String {
        switch self {
        case .me: "My avatar"
        case .author(let author): "Avatar for \(author.name)"
        }
    }
}

struct AvatarAssignment: Codable, Equatable, Identifiable {
    let author: AvatarIdentity
    let preset: AvatarPreset
    var id: String { author.id }
}

struct AvatarAppearance: Equatable {
    let mine: AvatarPreset?
    let myIdentities: Set<String>
    let assignments: [String: AvatarAssignment]

    func preset(for author: AvatarIdentity) -> AvatarPreset? {
        if myIdentities.contains(author.id), let mine { return mine }
        return assignments[author.id]?.preset
    }
}

@Observable
@MainActor
final class AvatarPreferences {
    private struct Saved: Codable {
        var mine: AvatarPreset?
        var assignments: [String: AvatarAssignment] = [:]
    }

    private static let key = "authorAvatars.v1"
    private let defaults: UserDefaults
    private var saved: Saved

    var gitAuthor: AvatarIdentity?
    var githubAuthor: AvatarIdentity?
    var editing: AvatarTarget?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saved = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    }

    var mine: AvatarPreset? { saved.mine }

    var assignments: [AvatarAssignment] {
        saved.assignments.values.sorted { $0.author.name.localizedStandardCompare($1.author.name) == .orderedAscending }
    }

    var appearance: AvatarAppearance {
        AvatarAppearance(mine: saved.mine, myIdentities: Set([gitAuthor?.id, githubAuthor?.id].compactMap { $0 }),
                         assignments: saved.assignments)
    }

    func target(for author: AvatarIdentity) -> AvatarTarget {
        appearance.myIdentities.contains(author.id) ? .me : .author(author)
    }

    func preset(for target: AvatarTarget) -> AvatarPreset? {
        switch target {
        case .me: saved.mine
        case .author(let author): saved.assignments[author.id]?.preset
        }
    }

    func save(_ preset: AvatarPreset?, for target: AvatarTarget) {
        switch target {
        case .me: saved.mine = preset
        case .author(let author):
            saved.assignments[author.id] = preset.map { AvatarAssignment(author: author, preset: $0) }
        }
        if let data = try? JSONEncoder().encode(saved) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
