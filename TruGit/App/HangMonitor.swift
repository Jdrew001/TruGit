import Foundation

/// The timer, outstanding ping and report are confined to one serial queue.
/// Report writing must work even if the main actor never runs again.
final class HangMonitor: @unchecked Sendable {
    private let queue = DispatchQueue(label: "TruGit.responsiveness", qos: .utility)
    private let stack: TGMainStack
    private let folder: URL?
    private var timer: DispatchSourceTimer?
    private var pending: DispatchTime?
    private var context = "Opening TruGit"
    private var report: HangReport?
    private var onRecovery: (@MainActor @Sendable () async -> Void)?

    @MainActor init() {
        stack = TGCurrentStack()
        folder = CrashReports.folder
    }

    func start(onRecovery: @escaping @MainActor @Sendable () async -> Void) {
        guard folder != nil else { return }
        queue.async {
            guard self.timer == nil else { return }
            self.onRecovery = onRecovery
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.setEventHandler { [weak monitor = self] in monitor?.tick() }
            timer.schedule(deadline: .now(), repeating: .seconds(1), leeway: .milliseconds(100))
            self.timer = timer
            timer.resume()
        }
    }

    func stop() {
        queue.async {
            self.timer?.cancel()
            self.timer = nil
            self.pending = nil
            self.report = nil
            self.onRecovery = nil
        }
    }

    func updateContext(_ context: String) {
        queue.async { self.context = context }
    }

    enum ConversationPhase: String {
        case loading = "loading conversation"
        case description = "rendering PR description"
        case comments = "rendering PR comments"
    }

    private var lastPhase: (ConversationPhase, DispatchTime)?

    // Enqueued before SwiftUI measures new content. Keep this as a breadcrumb,
    // since a stalled main thread can't report which layout pass is running.
    func record(_ phase: ConversationPhase?) {
        queue.async { self.lastPhase = phase.map { ($0, .now()) } }
    }

    private func tick() {
        guard let folder else { return }
        let now = DispatchTime.now()
        guard let pending else {
            self.pending = now
            // Common modes include menu tracking and modal event loops.
            CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) { [weak self] in
                self?.queue.async { [weak self] in self?.responded(to: now) }
            }
            CFRunLoopWakeUp(CFRunLoopGetMain())
            return
        }
        guard now >= pending + .seconds(3) else { return }
        if report == nil {
            var activity = context
            if let (phase, time) = lastPhase, time + .seconds(5) >= pending {
                activity += " · recent activity: " + phase.rawValue
            }
            report = HangReport(folder: folder, context: activity)
        }
        guard let report, report.samples < 3 else { return }
        report.sample(stack)
        report.save(since: pending, recovered: false)
    }

    private func responded(to start: DispatchTime) {
        guard pending == start else { return }
        pending = nil
        guard let report else { return }
        report.save(since: start, recovered: true)
        self.report = nil
        if let onRecovery { Task { await onRecovery() } }
    }
}

private final class HangReport {
    private let file: URL
    private let context: String
    private let date = Date()
    private var firstCPU: Int64?
    private var firstTime = DispatchTime.now()
    private var stacks = [String]()
    private var images = [String: String]()
    private var busy: Double?
    private(set) var samples = 0

    init(folder: URL, context: String) {
        self.file = folder.appending(path: "Hang-\(UUID().uuidString).txt")
        self.context = context
    }

    func sample(_ stack: TGMainStack) {
        var addresses = [UInt](repeating: 0, count: 96)
        var cpu: Int64 = -1
        let count = TGSampleMain(stack, &addresses, 96, &cpu)
        let now = DispatchTime.now()
        if cpu >= 0 {
            if let firstCPU {
                let elapsed = Double(now.uptimeNanoseconds - firstTime.uptimeNanoseconds) / 1_000
                busy = min(100, max(0, Double(cpu - firstCPU) * 100 / elapsed))
            } else {
                firstCPU = cpu
                firstTime = now
            }
        }
        samples += 1
        let frames = addresses.prefix(Int(count)).compactMap(describe)
        let trace = frames.isEmpty ? "Stack unavailable" : frames.joined(separator: "\n")
        if stacks.last != trace { stacks.append(trace) }
    }

    private func describe(_ address: UInt) -> String? {
        var info = Dl_info()
        guard let pointer = UnsafeRawPointer(bitPattern: address), dladdr(pointer, &info) != 0,
              let path = info.dli_fname, let base = info.dli_fbase else { return nil }
        let image = String(cString: path)
        let name = (image as NSString).lastPathComponent
        let app = name == "TruGit" || name == "TruGit.debug.dylib"
        guard app || image.hasPrefix("/System/Library/") || image.hasPrefix("/usr/lib/") else { return nil }
        if app && images[name] == nil {
            var uuid = UUID().uuid
            let found = withUnsafeMutableBytes(of: &uuid) { bytes in
                TGImageUUID(base, bytes.bindMemory(to: UInt8.self).baseAddress)
            }
            if found {
                images[name] = "\(UUID(uuid: uuid).uuidString) · base 0x\(String(UInt(bitPattern: base), radix: 16))"
            }
        }
        let offset = address - UInt(bitPattern: base)
        // Only static symbol names and image-relative offsets. No stack contents or paths.
        var frame = "\(name) + 0x\(String(offset, radix: 16))"
        if let symbol = info.dli_sname {
            let label = String(cString: symbol)
            if !label.contains("/") && !label.contains("\n") { frame += "  " + label.prefix(200) }
        }
        return frame
    }

    func save(since start: DispatchTime, recovered: Bool) {
        #if arch(arm64)
        let architecture = "arm64"
        #else
        let architecture = "x86_64"
        #endif
        let seconds = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e9
        let duration = String(format: "%.1f", seconds)
        var lines = [
            AppVersion.display, date.ISO8601Format(),
            "macOS \(ProcessInfo.processInfo.operatingSystemVersionString) · \(architecture)",
            recovered ? "Main thread recovered after \(duration) seconds" : "Main thread unresponsive for at least \(duration) seconds",
            "Last activity: " + context
        ]
        if let busy {
            let activity = busy < 10 ? "mostly waiting" : busy > 80 ? "mostly busy" : "intermittently busy"
            lines.append("Main thread CPU during sampling: \(Int(busy.rounded()))% (\(activity))")
        }
        lines.append("Main thread samples: \(samples) · repeated stacks collapsed")
        for (name, info) in images.sorted(by: { $0.key < $1.key }) { lines.append("\(name) · \(info)") }
        for (index, trace) in stacks.enumerated() { lines.append("\nStack \(index + 1), newest frame first\n" + trace) }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        } catch {
            // Later samples retry the write. Keep the watchdog independent of the UI.
        }
    }
}
