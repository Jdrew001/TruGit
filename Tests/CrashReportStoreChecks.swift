import Foundation

// Run with the standalone Swift compiler using the command in Release/README.md.
@main
struct CrashReportStoreChecks {
    static func main() async throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appending(path: UUID().uuidString)
        let source = root.appending(path: "DiagnosticReports")
        let folder = root.appending(path: "CrashReports")
        try files.createDirectory(at: source, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        let identifier = "com.example.TruGit"
        let store = CrashReportStore(source: source, folder: folder, bundleID: identifier)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let image = UUID().uuidString
        let sensitive = "private-repository-123"

        func write(_ date: Date, bundle: String = "com.example.TruGit", nonFatal: Bool = false,
                   captureTime: String? = nil) throws {
            let incident = UUID().uuidString
            let header: [String: Any] = ["bug_type": "309", "bundleID": bundle, "incident_id": incident,
                                         "app_version": "3.0.1", "build_version": "77", "timestamp": date.ISO8601Format()]
            var details: [String: Any] = [
                "faultingThread": 0, "cpuType": "ARM-64", "osVersion": ["train": "macOS 27.0.1"],
                "isNonFatal": nonFatal, "exception": ["type": "EXC_BAD_ACCESS", "signal": "SIGSEGV"],
                "termination": ["namespace": "SIGNAL", "code": 11, "indicator": sensitive],
                "asi": ["fatalError": [sensitive]], "procPath": "/Users/\(sensitive)/TruGit",
                "usedImages": [["name": "TruGit", "uuid": image, "base": 4294967296, "path": sensitive]],
                "threads": [["frames": [["imageIndex": 0, "imageOffset": 200, "symbol": sensitive]]]]
            ]
            details["captureTime"] = captureTime
            let data = try JSONSerialization.data(withJSONObject: header) + Data([10]) + JSONSerialization.data(withJSONObject: details)
            try data.write(to: source.appending(path: "TruGit-\(incident).ips"))
        }

        try write(now, captureTime: "2027-01-15 01:59:58.1234 -0600")
        try write(now, bundle: "unrelated.app")
        try write(now, nonFatal: true)
        try write(now.addingTimeInterval(-31 * 86400))
        try Data("partial".utf8).write(to: source.appending(path: "TruGit-partial.ips"))
        let first = try await store.scan(now: now)
        precondition(first.reports.count == 1 && first.latestNew?.id == first.reports[0].id)
        let report = first.reports[0]
        precondition(abs(report.date.timeIntervalSince(now) + 1.877) < 0.01)
        for value in ["TruGit 3.0.1 · Build 77", "macOS 27.0.1", "ARM-64", "EXC_BAD_ACCESS", "SIGNAL 11", "0xc8", image] {
            precondition(report.text.contains(value), "Missing \(value)")
        }
        precondition(!report.text.contains(sensitive))
        let relaunched = CrashReportStore(source: source, folder: folder, bundleID: identifier)
        let unchanged = try await relaunched.scan(now: now)
        precondition(unchanged.latestNew == nil)
        try await relaunched.delete(report.id, hang: false)
        let deleted = try await relaunched.scan(now: now)
        precondition(deleted.reports.isEmpty)

        for day in 1...23 { try write(now.addingTimeInterval(Double(-day * 86400))) }
        let hang = folder.appending(path: "Hang-\(UUID().uuidString).txt")
        try "Hang".write(to: hang, atomically: true, encoding: .utf8)
        try files.setAttributes([.modificationDate: now], ofItemAtPath: hang.path)
        let retained = try await store.scan(now: now)
        precondition(retained.reports.count == 20 && retained.latestNew?.isHang == true)
        precondition(retained.reports.last?.date == now.addingTimeInterval(-19 * 86400))
        let expired = try await store.scan(now: now.addingTimeInterval(31 * 86400))
        precondition(expired.reports.isEmpty && !files.fileExists(atPath: hang.path))
        let remaining = try files.contentsOfDirectory(atPath: folder.path)
        precondition(remaining == [".seen.json"])
        print("Crash and hang report checks passed")
    }
}
