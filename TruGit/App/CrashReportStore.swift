import Foundation

struct CrashReport: Identifiable, Sendable {
    let id: UUID
    let date: Date
    let file: URL
    let text: String
    var isHang: Bool { file.lastPathComponent.hasPrefix("Hang-") }
    var kind: String { isHang ? "Hang" : "Crash" }
}

/// Apple writes two JSON objects to an IPS file. Only copy the diagnostic fields
/// we need. In particular, omit paths, device identifiers, messages and symbols
/// that might contain user input. Image offsets and UUIDs allow symbolication.
private struct CrashIncident {
    typealias Object = [String: Any]

    let id: UUID
    let date: Date
    let header: Object
    let details: Object

    init?(file: URL, bundleID: String, seen: [UUID: Date]) {
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= 32 * 1024 * 1024, let data = try? Data(contentsOf: file),
              let split = data.firstIndex(of: 10),
              let header = try? JSONSerialization.jsonObject(with: data[..<split]) as? Object,
              header["bundleID"] as? String == bundleID, header["bug_type"] as? String == "309",
              let rawID = header["incident_id"] as? String, let id = UUID(uuidString: rawID), seen[id] == nil,
              let details = try? JSONSerialization.jsonObject(with: data[(split + 1)...]) as? Object,
              !Self.flag(details["isNonFatal"]), !Self.flag(details["isSimulated"]),
              let date = Self.timestamp(details["captureTime"]) ?? Self.timestamp(header["timestamp"]) else { return nil }
        self.header = header
        self.details = details
        self.id = id
        self.date = date
    }

    private static func flag(_ value: Any?) -> Bool {
        if let value = value as? String { return (value as NSString).boolValue }
        return (value as? NSNumber)?.boolValue == true
    }

    private static func timestamp(_ value: Any?) -> Date? {
        guard let value = value as? String else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd HH:mm:ss.SSSS Z", "yyyy-MM-dd HH:mm:ss Z",
                       "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX", "yyyy-MM-dd'T'HH:mm:ssXXXXX"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: value) { return date }
        }
        return nil
    }

    private func field(_ value: Any?, matching pattern: Regex<Substring>) -> String {
        guard let value = value as? String, value.count <= 64,
              value.wholeMatch(of: pattern) != nil else { return "unknown" }
        return value
    }

    var text: String {
        let version = field(header["app_version"], matching: /[0-9.]+/)
        let build = field(header["build_version"], matching: /[0-9.]+/)
        let os = details["osVersion"] as? Object
        let system = field(os?["train"] ?? header["os_version"], matching: /macOS [0-9.]+(?: \([0-9]+[A-Z][0-9]+[a-z]?\))?/)
        let architecture = field(details["cpuType"], matching: /(?:ARM-64|X86-64|arm64e?|x86_64)/)
        let exception = details["exception"] as? Object
        let type = field(exception?["type"], matching: /EXC_[A-Z_]+/)
        let signal = field(exception?["signal"], matching: /SIG[A-Z]+/)
        let termination = details["termination"] as? Object
        let namespace = field(termination?["namespace"], matching: /[A-Z_]+/)
        let code = (termination?["code"] as? NSNumber)?.stringValue ?? "unknown"
        var lines = [
            "TruGit \(version) · Build \(build)", date.ISO8601Format(), "\(system) · \(architecture)",
            "Exception: \(type) (\(signal))", "Termination: \(namespace) \(code)", ""
        ]
        let threads = details["threads"] as? [Object] ?? []
        var frames: [Object] = []
        if let index = details["faultingThread"] as? Int ?? threads.firstIndex(where: { Self.flag($0["triggered"]) }),
           threads.indices.contains(index) {
            lines.append("Crashed thread \(index)")
            frames = threads[index]["frames"] as? [Object] ?? []
        } else {
            lines.append("Crashed thread unavailable")
        }
        let images = details["usedImages"] as? [Object] ?? []
        var included = Set<Int>()
        for (number, frame) in frames.prefix(256).enumerated() {
            guard let image = frame["imageIndex"] as? Int, images.indices.contains(image),
                  let offset = frame["imageOffset"] as? UInt64 else { continue }
            included.insert(image)
            lines.append("\(number)  [\(image)] + 0x\(String(offset, radix: 16))")
        }
        lines.append("\nBinary images · load address and UUID")
        if let slice = header["slice_uuid"] as? String, let uuid = UUID(uuidString: slice) {
            lines.append("TruGit UUID \(uuid.uuidString)")
        }
        for index in images.indices {
            let image = images[index]
            let name = image["name"] as? String
            let app = name == "TruGit" || name == "TruGit.debug.dylib"
            guard app || included.contains(index) else { continue }
            let label = app ? (name ?? "TruGit") : "Image"
            let base = (image["base"] as? UInt64).map { "0x" + String($0, radix: 16) } ?? "unknown"
            let uuid = (image["uuid"] as? String).flatMap(UUID.init(uuidString:))?.uuidString ?? "unknown"
            lines.append("[\(index)] \(label)  \(base)  \(uuid)")
        }
        return lines.joined(separator: "\n")
    }
}

actor CrashReportStore {
    struct Scan: Sendable {
        let reports: [CrashReport]
        let latestNew: CrashReport?
        let readError: Bool
    }

    private let source: URL
    private let folder: URL
    private let bundleID: String
    private let files = FileManager.default

    init(source: URL, folder: URL, bundleID: String) {
        self.source = source
        self.folder = folder
        self.bundleID = bundleID
    }

    private func reportFile(_ id: UUID, hang: Bool = false) -> URL {
        folder.appending(path: "\(hang ? "Hang" : "TruGit")-\(id.uuidString).txt")
    }

    private func regularFile(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.fileResourceTypeKey]).fileResourceType) == .regular
    }

    func delete(_ id: UUID, hang: Bool) throws {
        let file = reportFile(id, hang: hang)
        if regularFile(file) { try files.removeItem(at: file) }
    }

    func scan(now: Date = .now) throws -> Scan {
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Keep only incident IDs and timestamps after deletion, so an original
        // still in DiagnosticReports won't cause the same report to reappear.
        let ledger = folder.appending(path: ".seen.json")
        var seen: [UUID: Date] = [:]
        if regularFile(ledger) {
            seen = try JSONDecoder().decode([UUID: Date].self, from: Data(contentsOf: ledger))
        }
        let cutoff = now.addingTimeInterval(-30 * 86400)
        let candidates: [URL]
        var unavailable = false
        do {
            candidates = try files.contentsOfDirectory(at: source, includingPropertiesForKeys: [.fileResourceTypeKey, .fileSizeKey])
        } catch {
            candidates = []
            unavailable = (error as? CocoaError)?.code != .fileReadNoSuchFile
        }
        var imported = Set<UUID>()
        for file in candidates where file.lastPathComponent.hasPrefix("TruGit-") && file.pathExtension == "ips" {
            guard regularFile(file), let incident = CrashIncident(file: file, bundleID: bundleID, seen: seen),
                  incident.date >= cutoff, incident.date <= now else { continue }
            try incident.text.write(to: reportFile(incident.id), atomically: true, encoding: .utf8)
            seen[incident.id] = incident.date
            imported.insert(incident.id)
        }
        let local = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey, .fileResourceTypeKey])
        var hangs = Set<UUID>()
        for file in local where file.lastPathComponent.hasPrefix("Hang-") && file.pathExtension == "txt" {
            let rawID = file.deletingPathExtension().lastPathComponent.dropFirst("Hang-".count)
            guard let id = UUID(uuidString: String(rawID)), regularFile(file),
                  let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { continue }
            hangs.insert(id)
            if seen[id] == nil {
                imported.insert(id)
                seen[id] = date
            }
        }
        var reports: [CrashReport] = []
        for (id, date) in seen.sorted(by: { $0.value > $1.value }) {
            let hang = hangs.contains(id)
            if date < cutoff || reports.count >= 20 {
                try delete(id, hang: hang)
                continue
            }
            let file = reportFile(id, hang: hang)
            guard regularFile(file) else { continue }
            guard let text = try? String(contentsOf: file, encoding: .utf8) else {
                unavailable = true
                continue
            }
            reports.append(CrashReport(id: id, date: date, file: file, text: text))
        }
        try JSONEncoder().encode(seen.filter { $0.value >= cutoff }).write(to: ledger, options: .atomic)
        return Scan(reports: reports, latestNew: reports.first { imported.contains($0.id) }, readError: unavailable)
    }
}
