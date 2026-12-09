import Foundation
import SwiftUI

public enum CronView: String, CaseIterable, Identifiable {
    case jobs = "Jobs"
    case calendar = "Calendar"
    case history = "History"
    case health = "Health"
    case templates = "Templates"
    case launchAgents = "LaunchAgents"
    case backups = "Backups"
    public var id: String { rawValue }
    public var symbol: String {
        switch self {
        case .jobs: return "list.bullet.rectangle"
        case .calendar: return "calendar"
        case .history: return "clock.arrow.circlepath"
        case .health: return "stethoscope"
        case .templates: return "square.stack.3d.up"
        case .launchAgents: return "gearshape.2"
        case .backups: return "externaldrive.badge.timemachine"
        }
    }
    public var shortcut: String {
        switch self {
        case .jobs: return "⌘1"
        case .calendar: return "⌘2"
        case .history: return "⌘3"
        case .health: return "⌘4"
        case .templates: return "⌘5"
        case .launchAgents: return "⌘6"
        case .backups: return "⌘7"
        }
    }
    /// The one sidebar: Scheduled Jobs, Calendar, History, Needs attention,
    /// Ready-made, Backups. LaunchAgents stays reachable via the command
    /// palette and the calendar overlay — quiet, not competing for attention.
    public static let sidebarViews: [CronView] = [.jobs, .calendar, .history, .health, .templates, .backups]

    // Display labels (single plain-English set; no second mode).
    public var label: String {
        switch self {
        case .jobs: return "Scheduled Jobs"
        case .calendar: return "Calendar"
        case .history: return "History"
        case .health: return "Needs attention"
        case .templates: return "Workshop"
        case .launchAgents: return "LaunchAgents"
        case .backups: return "Backups"
        }
    }
}

/// Central app state. Owns the document, applies edits to the real crontab
/// (with backup), keeps an undo stack, and publishes transient toasts.
@MainActor
public final class CronStore: ObservableObject {
    @Published public var document: CrontabDocument = CrontabDocument() {
        didSet { refreshUpcomingCache() }
    }
    /// Cached glance data (recomputed only when the document changes, never per render).
    @Published public private(set) var upcoming: [Upcoming] = []
    @Published public var selection: Set<UUID> = []
    @Published public var view: CronView = .jobs
    @Published public var filterText: String = ""
    @Published public var isPalettePresented: Bool = false
    @Published public var showSettings: Bool = false
    @Published public var toast: Toast?
    @Published public var lastSavedAt: Date?
    @Published public var showLaunchAgentsOverlay: Bool = true
    @Published public var shellPath: String = UserDefaults.standard.string(forKey: "shellPath") ?? "/bin/zsh"
    /// CronBar is a single-mode app: the calm Simple experience is the product.
    /// (Kept as a named constant so call sites read as intent, not plumbing.)
    public var isSimple: Bool { true }

    public let crontabService: CrontabService
    public let historyStore: HistoryStore

    private var undoStack: [CrontabDocument] = []
    public var canUndo: Bool { !undoStack.isEmpty }

    public struct Toast: Identifiable, Equatable {
        public var id = UUID()
        public var message: String
        public var undoable: Bool
    }

    public init() {
        // Pre-single-mode installs may carry a Pro preference: discard it.
        UserDefaults.standard.removeObject(forKey: "interfaceMode")
        let service = CrontabService()
        self.crontabService = service
        self.historyStore = HistoryStore(supportDirectory: service.supportDirectory)
        reloadFromService()
        // Screenshot/demo hook: CRONBAR_VIEW=calendar|jobs|history|health|templates|launchAgents|backups
        if let raw = ProcessInfo.processInfo.environment["CRONBAR_VIEW"],
           let v = CronView(rawValue: raw) ?? CronView.allCases.first(where: { $0.rawValue.lowercased() == raw.lowercased() }) {
            view = v
        }
        if ProcessInfo.processInfo.environment["CRONBAR_PALETTE"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.isPalettePresented = true
            }
        }
        if ProcessInfo.processInfo.environment["CRONBAR_EDITOR"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: Notification.Name("CronBarNewJob"), object: nil)
            }
        }
    }

    // MARK: Derived

    public var jobs: [CronJob] { document.jobs }

    public var filteredJobs: [CronJob] {
        let q = filterText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return jobs }
        return jobs.filter {
            $0.name.lowercased().contains(q) || $0.command.lowercased().contains(q)
            || $0.schedule.expression.lowercased().contains(q)
            || $0.tags.contains(where: { $0.lowercased().contains(q) })
        }
    }

    public var healthIssues: [HealthIssue] { HealthChecker.check(document: document) }

    public var nextRunJob: CronJob? { upcoming.first?.job }

    public struct Upcoming: Identifiable {
        public var id: String
        public var job: CronJob
        public var date: Date
    }

    func refreshUpcomingCache() {
        var pairs: [(CronJob, Date)] = []
        let now = Date()
        for job in jobs where job.isEnabled {
            for date in job.schedule.nextRuns(after: now, count: 3) {
                pairs.append((job, date))
            }
        }
        // One entry per job NAME (its soonest firing) — glance surfaces must not
        // repeat identical names ("sleep" x3) or the same job nine times.
        var seen: Set<String> = []
        upcoming = pairs.sorted { $0.1 < $1.1 }
            .filter { seen.insert($0.0.name.lowercased().trimmingCharacters(in: .whitespaces)).inserted }
            .prefix(12)
            .map { Upcoming(id: "\($0.0.id)-\($0.1.timeIntervalSince1970)", job: $0.0, date: $0.1) }
    }

    // MARK: Loading / saving

    public func reloadFromService() {
        let (text, _) = crontabService.load()
        document = CrontabDocument.parse(text)
        // Stable IDs: parse assigns fresh UUIDs each load; keep selection by command+expr best-effort.
        if selection.count > 1 { selection = [] }
    }

    /// Apply a mutated document: push undo, persist via service, toast result.
    public func apply(_ newDocument: CrontabDocument, toastMessage: String? = nil) {
        undoStack.append(document)
        if undoStack.count > 50 { undoStack.removeFirst() }
        document = newDocument
        let ok = crontabService.save(document)
        if ok {
            lastSavedAt = Date()
            if let toastMessage { showToast(toastMessage, undoable: true) }
        } else {
            // Keep the in-memory edit but surface the failure loudly (no silent loss).
            let reason = crontabService.lastError ?? "unknown error"
            showToast("Saved locally only — system crontab rejected the change: \(reason)", undoable: true)
        }
    }

    public func undo() {
        guard let previous = undoStack.popLast() else { return }
        document = previous
        let ok = crontabService.save(document)
        showToast(ok ? "Undone — previous crontab restored." : "Undo applied in memory; system save failed: \(crontabService.lastError ?? "")", undoable: false)
        if ok { lastSavedAt = Date() }
    }

    public func showToast(_ message: String, undoable: Bool) {
        toast = Toast(message: message, undoable: undoable)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            // Caller may replace toast; only clear if still current-ish (id check is best-effort).
            if self.toast?.message == message { self.toast = nil }
        }
    }

    // MARK: Job mutations

    public func addJob(_ job: CronJob, toast: Bool = true) {
        apply(document.appendingJob(job), toastMessage: toast ? "Added “\(job.name)”." : nil)
        selection = [job.id]
    }

    public func updateJob(_ job: CronJob) {
        apply(document.replacingJob(job), toastMessage: "Updated “\(job.name)” — \(job.schedule.expression)")
    }

    public func deleteJobs(ids: Set<UUID>) {
        let names = jobs.filter { ids.contains($0.id) }.map(\.name)
        apply(document.removingJobs(ids: ids), toastMessage: "Deleted \(names.joined(separator: ", ")).")
        selection.subtract(ids)
    }

    public func setEnabled(_ ids: Set<UUID>, _ enabled: Bool) {
        var doc = document
        for i in doc.lines.indices {
            if case .job(var j) = doc.lines[i], ids.contains(j.id) {
                j.isEnabled = enabled; doc.lines[i] = .job(j)
            }
        }
        apply(doc, toastMessage: enabled ? "Enabled \(ids.count) job(s)." : "Disabled \(ids.count) job(s) (kept in file as comments).")
    }

    public func duplicateJobs(ids: Set<UUID>) {
        var doc = document
        let copies = jobs.filter { ids.contains($0.id) }.map { orig -> CronJob in
            var c = orig; c.id = UUID(); c.name = orig.name + " copy"; c.originalExpression = nil; return c
        }
        for c in copies { doc = doc.appendingJob(c) }
        apply(doc, toastMessage: "Duplicated \(copies.count) job(s).")
    }

    /// Drag-reschedule: returns human-readable old → new for the toast.
    @discardableResult
    public func reschedule(jobID: UUID, toHour: Int, minute: Int, weekdayDelta: Int) -> String? {
        guard let job = jobs.first(where: { $0.id == jobID }) else { return nil }
        let oldExpr = job.schedule.expression
        let newSchedule = job.schedule.dragged(toHour: toHour, minute: minute, weekdayDelta: weekdayDelta)
        guard newSchedule.expression != oldExpr else { return nil }
        var updated = job.withSchedule(newSchedule)
        updated.originalExpression = nil
        apply(document.replacingJob(updated), toastMessage: "Rescheduled “\(job.name)”: \(oldExpr) → \(newSchedule.expression)")
        return "\(oldExpr) → \(newSchedule.expression)"
    }

    public func runNow(jobID: UUID) {
        guard let job = jobs.first(where: { $0.id == jobID }) else { return }
        showToast("Running “\(job.name)” now…", undoable: false)
        let shell = shellPath
        Task { @MainActor in
            let entry = await historyStore.runJobNow(job, shell: shell)
            if entry.succeeded == true {
                showToast("“\(job.name)” finished OK (\(entry.exitCode ?? 0)).", undoable: false)
            } else {
                showToast("“\(job.name)” exited \(entry.exitCode ?? -1). See History for output.", undoable: false)
            }
        }
    }

    // MARK: Cleanup / reset

    /// Normalize: drop exact-duplicate enabled lines, collapse 3+ blank lines.
    public func cleanCrontab() {
        var seen = Set<String>()
        var doc = CrontabDocument()
        var blankRun = 0
        for line in document.lines {
            switch line {
            case .blank:
                blankRun += 1
                if blankRun <= 1 { doc.lines.append(.blank) }
            case .job(let j) where j.isEnabled:
                blankRun = 0
                let key = "\(j.schedule.expression)|\(j.command)"
                if seen.contains(key) { continue }
                seen.insert(key); doc.lines.append(.job(j))
            default:
                blankRun = 0; doc.lines.append(line)
            }
        }
        apply(doc, toastMessage: "Crontab cleaned — duplicates removed, spacing normalized. (Backup taken.)")
    }

    public func resetCrontab() {
        undoStack.append(document)
        let ok = crontabService.clear()
        if ok {
            document = CrontabDocument()
            lastSavedAt = Date()
            showToast("Crontab cleared. A backup was saved first — restore anytime in Backups.", undoable: true)
        } else {
            showToast("Reset failed: \(crontabService.lastError ?? "unknown error")", undoable: false)
        }
    }

    public func restoreBackup(_ backup: CrontabService.Backup) {
        guard let text = crontabService.backupText(backup) else {
            showToast("Could not read that backup file.", undoable: false); return
        }
        apply(CrontabDocument.parse(text), toastMessage: "Restored backup from \(backup.date.formatted()).")
    }

    public func installToSystemCrontab() {
        if crontabService.installLocalToSystem(document) {
            lastSavedAt = Date()
            showToast("Installed to your real crontab (`crontab -l` will show it).", undoable: false)
        } else {
            showToast("Install failed: \(crontabService.lastError ?? "unknown error")", undoable: false)
        }
    }

    // MARK: Export helpers

    public func shareSummaryText() -> String {
        var lines = ["My crontab — generated by CronBar (\(Date().formatted(date: .abbreviated, time: .shortened)))\n"]
        for job in jobs {
            let next = job.schedule.nextRun(after: Date()).map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "—"
            lines.append("• \(job.name) — \(job.schedule.humanDescription) [\(job.schedule.expression)]")
            lines.append("  $ \(job.command)")
            lines.append("  \(job.isEnabled ? "Next: \(next)" : "Disabled")")
        }
        return lines.joined(separator: "\n")
    }

    public func icalText(for job: CronJob, count: Int = 30) -> String {
        let df = DateFormatter(); df.dateFormat = "yyyyMMdd'T'HHmmss"
        let uid = "\(job.id.uuidString)@cronbar"
        var out = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//CronBar//EN\r\n"
        for d in job.schedule.nextRuns(after: Date(), count: count) {
            out += "BEGIN:VEVENT\r\nUID:\(uid)-\(df.string(from: d))\r\nDTSTART:\(df.string(from: d))\r\nDTEND:\(df.string(from: d.addingTimeInterval(60)))\r\nSUMMARY:\(job.name) (cron)\r\nDESCRIPTION:\(job.command)\r\nEND:VEVENT\r\n"
        }
        out += "END:VCALENDAR\r\n"
        return out
    }
}

extension View {
    /// Show a kbd-style shortcut hint (Cron elevated mono hints to first-class UI).
    func kbdHint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4).padding(.vertical, 1)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.primary.opacity(0.12), lineWidth: 0.5))
    }
}
