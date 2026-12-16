import AppKit
import SwiftUI

@MainActor @Observable
final class CrashReports {
    #if TRUGIT_E2E
    private static let testRoot = ProcessInfo.processInfo.environment["TRUGIT_CRASH_TEST_ROOT"].map { URL(filePath: $0) }
    static let folder = testRoot?.appending(path: "CrashReports")
    private static let source = testRoot?.appending(path: "DiagnosticReports")
    #else
    static let folder: URL? = URL.applicationSupportDirectory.appending(path: "TruGit/CrashReports")
    private static let source: URL? = URL.libraryDirectory.appending(path: "Logs/DiagnosticReports")
    #endif

    private let store: CrashReportStore?
    private(set) var items: [CrashReport] = []
    private(set) var error: String?
    var notice: CrashReport?
    var showingReports = false

    init() {
        if let folder = Self.folder, let source = Self.source, let id = Bundle.main.bundleIdentifier {
            store = CrashReportStore(source: source, folder: folder, bundleID: id)
        } else {
            store = nil
        }
    }

    func scan() async {
        guard let store else { return }
        do {
            let result = try await store.scan()
            items = result.reports
            error = result.readError ? "TruGit couldn’t read all reports on this Mac." : nil
            if let report = result.latestNew, !showingReports {
                notice = report
            } else if !items.contains(where: { $0.id == notice?.id }) {
                notice = nil
            }
        } catch {
            self.error = "TruGit couldn’t load reports from this Mac."
        }
    }

    func delete(_ report: CrashReport) async {
        do {
            try await store?.delete(report.id, hang: report.isHang)
            items.removeAll { $0.id == report.id }
            if notice?.id == report.id { notice = nil }
        } catch {
            self.error = "TruGit couldn’t delete this report."
        }
    }
}

struct CrashNotice: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    let reports: CrashReports

    var body: some View {
        if let report = reports.notice {
            HStack(spacing: zoom(12)) {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(theme.pull.amber)
                VStack(alignment: .leading, spacing: zoom(2)) {
                    Text(report.isHang ? "TruGit stopped responding" : "TruGit quit unexpectedly")
                        .font(zoom.font(.callout).weight(.semibold))
                    Text("A report was saved on this Mac.")
                        .font(zoom.font(.caption)).foregroundStyle(.secondary)
                }
                Spacer()
                Button("View Report") { reports.showingReports = true }
                CopyReportButton(report: report)
                Button("Dismiss") { reports.notice = nil }
                    .buttonStyle(.borderless).foregroundStyle(.secondary)
            }
            .font(zoom.font(.callout))
            .padding(.horizontal, zoom(16)).padding(.vertical, zoom(10))
            .background(theme.workspace.panel)
            .overlay(alignment: .top) { theme.workspace.divider.frame(height: 1) }
        }
    }
}

struct CrashReportsView: View {
    @Environment(\.appZoomLevel) private var zoom
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    let reports: CrashReports
    @State private var selection: UUID?
    @State private var deleting: CrashReport?

    private var current: CrashReport? {
        reports.items.first { $0.id == selection } ?? reports.items.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(14)) {
            WorkspaceModalHeading(title: "Crash & Hang Reports",
                                  message: "TruGit keeps up to 20 reports on this Mac for 30 days. Nothing is uploaded.")
            if let error = reports.error {
                HStack {
                    Text(error).foregroundStyle(theme.pull.amber)
                    Button("Retry") { Task { await reports.scan() } }
                }
            }
            if let report = current {
                AppPicker("Report", selection: Binding(get: { report.id }, set: { selection = $0 }),
                          options: reports.items.map(\.id)) { id in
                    guard let item = reports.items.first(where: { $0.id == id }) else { return "Choose a report" }
                    return "\(item.kind) · \(item.date.formatted(date: .abbreviated, time: .standard))"
                }
                ScrollView {
                    Text(verbatim: report.text)
                        .textSelection(.enabled)
                        .font(zoom.font(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(zoom(12))
                        .accessibilityIdentifier("Crash report preview")
                }
                .background(theme.workspace.history, in: RoundedRectangle(cornerRadius: zoom(6)))
                .id(report.id)
            } else {
                ContentUnavailableView("No Crash or Hang Reports", systemImage: "doc.text.magnifyingglass")
            }
            HStack(spacing: zoom(10)) {
                if let report = current {
                    CopyReportButton(report: report)
                    Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([report.file]) }
                    Button("Delete", role: .destructive) { deleting = report }
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(zoom(22))
        .frame(width: zoom(565), height: zoom(388))
        .task {
            selection = reports.notice?.id
            reports.notice = nil
            await reports.scan()
        }
        .workspaceConfirmation(item: $deleting) { report in
            WorkspaceDecision(title: "Delete this report?",
                              message: "This permanently removes TruGit’s saved copy from this Mac.", icon: "trash",
                              actions: [.init(title: "Delete Report", destructive: true) {
                                  Task { await reports.delete(report) }
                              }])
        }
    }
}

private struct CopyReportButton: View {
    let report: CrashReport
    @State private var copied = false

    var body: some View {
        Button(copied ? "Copied" : "Copy Report") {
            #if TRUGIT_E2E
            let clipboard = NSPasteboard.withUniqueName()
            defer { clipboard.releaseGlobally() }
            #else
            let clipboard = NSPasteboard.general
            #endif
            clipboard.clearContents()
            copied = clipboard.setString(report.text, forType: .string)
            #if TRUGIT_E2E
            copied = copied && clipboard.string(forType: .string) == report.text
            #endif
        }
        .onChange(of: report.id) { copied = false }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = false }
        }
    }
}
