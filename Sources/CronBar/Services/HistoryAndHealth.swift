import Foundation

// MARK: - HistoryStore

/// Persists CronBar-side execution journal (Run Now) + imported system-log entries.
@MainActor
public final class HistoryStore: ObservableObject {
    @Published public private(set) var entries: [HistoryEntry] = []
    private let fileURL: URL

    public init(supportDirectory: URL) {
        self.fileURL = supportDirectory.appendingPathComponent("history.json")
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        entries = (try? decoder.decode([HistoryEntry].self, from: data)) ?? []
    }

    public func save() {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(entries) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }

    public func add(_ entry: HistoryEntry) {
        entries.insert(entry, at: 0)
        entries = Array(entries.prefix(2000))
        save()
    }

    public func update(_ entry: HistoryEntry) {
        if let i = entries.firstIndex(where: { $0.id == entry.id }) { entries[i] = entry }
        save()
    }

    public func importSystemLog(_ imported: [HistoryEntry]) {
        // Dedupe on (startedAt, command).
        let keys = Set(entries.map { "\($0.startedAt.timeIntervalSince1970)|\($0.command)" })
        let fresh = imported.filter { !keys.contains("\($0.startedAt.timeIntervalSince1970)|\($0.command)") }
        entries.append(contentsOf: fresh)
        entries.sort { $0.startedAt > $1.startedAt }
        entries = Array(entries.prefix(2000))
        save()
    }

    public func clear() { entries = []; save() }

    public func entries(for jobID: UUID?) -> [HistoryEntry] {
        guard let jobID else { return entries }
        return entries.filter { $0.jobID == jobID }
    }

    /// Run a job's command now (via login shell), capture output, journal the result.
    public func runJobNow(_ job: CronJob, shell: String = "/bin/zsh") async -> HistoryEntry {
        var entry = HistoryEntry(id: UUID(), jobID: job.id, jobName: job.name, command: job.command,
                                 startedAt: Date(), finishedAt: nil, exitCode: nil, output: nil, source: .runNow)
        add(entry)
        let started = entry.startedAt
        let result = await Self.execute(command: job.command, shell: shell)
        entry.finishedAt = Date()
        entry.exitCode = result.code
        let tail = String(result.output.suffix(8000))
        entry.output = tail.isEmpty ? nil : tail
        _ = started
        update(entry)
        return entry
    }

    static func execute(command: String, shell: String) async -> (code: Int32, output: String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: shell)
                p.arguments = ["-lc", command]
                let pipe = Pipe()
                p.standardOutput = pipe; p.standardError = pipe
                do {
                    try p.run()
                    // 120s watchdog.
                    DispatchQueue.global().asyncAfter(deadline: .now() + 120) {
                        if p.isRunning { p.terminate() }
                    }
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    p.waitUntilExit()
                    continuation.resume(returning: (p.terminationStatus, String(data: data, encoding: .utf8) ?? ""))
                } catch {
                    continuation.resume(returning: (-1, error.localizedDescription))
                }
            }
        }
    }

    /// Best-effort import from the unified log: `cron` CMD lines from the last 7 days.
    /// macOS cron logs lines like: cron[pid]: (user) CMD (command)
    public func importFromSystemLog() async -> Int {
        let imported = await Task.detached(priority: .utility) { () -> [HistoryEntry] in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
            p.arguments = ["show", "--last", "7d", "--style", "compact",
                           "--predicate", "process == \"cron\""]
            let pipe = Pipe(); p.standardOutput = pipe; p.standardError = Pipe()
            guard (try? p.run()) != nil else { return [] }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let text = String(data: data, encoding: .utf8) ?? ""
            return Self.parseCronLog(text)
        }.value
        importSystemLog(imported)
        return imported.count
    }

    nonisolated static func parseCronLog(_ text: String) -> [HistoryEntry] {
        var out: [HistoryEntry] = []
        let formatter = ISO8601DateFormatter()
        for line in text.components(separatedBy: "\n") {
            guard let cmdRange = line.range(of: "CMD (") else { continue }
            let command = String(line[cmdRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedCommand = command.hasSuffix(")") ? String(command.dropLast()) : command
            // Leading timestamp: "2026-12-09 07:00:01.123+0000 cron[123] ..."
            let stampPart = line.split(separator: " ").first.map(String.init) ?? ""
            let timePart = line.split(separator: " ").dropFirst().first.map(String.init) ?? "00:00:00"
            var date = Date()
            let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy-MM-dd HH:mm:ss"
            if let d = df.date(from: "\(stampPart) \(String(timePart.prefix(8)))") { date = d }
            _ = formatter
            out.append(HistoryEntry(id: UUID(), jobID: nil, jobName: CronJob.derivedName(from: trimmedCommand),
                                    command: trimmedCommand, startedAt: date, finishedAt: date,
                                    exitCode: nil, output: "Imported from system log (cron CMD).", source: .systemLog))
        }
        return out
    }
}

// MARK: - LaunchAgentService

public enum LaunchAgentService {
    public static func listUserAgents() -> [LaunchAgentInfo] {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents")
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension == "plist" }.compactMap(parse).sorted { $0.label < $1.label }
    }

    static func parse(_ url: URL) -> LaunchAgentInfo? {
        guard let data = try? Data(contentsOf: url),
              let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        else { return nil }
        let label = (obj["Label"] as? String) ?? url.deletingPathExtension().lastPathComponent
        var args: [String] = []
        if let arr = obj["ProgramArguments"] as? [String] { args = arr }
        else if let prog = obj["Program"] as? String { args = [prog] }
        let program = args.first ?? (obj["Program"] as? String) ?? "—"
        var calDesc: [String] = []; var calCron: [String] = []
        if let dict = obj["StartCalendarInterval"] as? [String: Any] {
            calDesc.append(describeCalendar(dict)); calCron.append(cronFromCalendar(dict))
        } else if let arr = obj["StartCalendarInterval"] as? [[String: Any]] {
            for d in arr { calDesc.append(describeCalendar(d)); calCron.append(cronFromCalendar(d)) }
        }
        let loaded = isLoaded(label: label)
        return LaunchAgentInfo(label: label, path: url.path, program: program, arguments: args,
                               runAtLoad: (obj["RunAtLoad"] as? Bool) ?? false,
                               startInterval: obj["StartInterval"] as? Int,
                               calendarDescriptions: calDesc, calendarCronEquivalents: calCron,
                               isLoaded: loaded)
    }

    static func isLoaded(label: String) -> Bool {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = ["list", label]
        let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
        guard (try? p.run()) != nil else { return false }
        _ = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    static func int(_ dict: [String: Any], _ key: String) -> Int? {
        (dict[key] as? NSNumber)?.intValue
    }

    static func describeCalendar(_ d: [String: Any]) -> String {
        var parts: [String] = []
        if let v = int(d, "Month") { parts.append("month \(v)") }
        if let v = int(d, "Day") { parts.append("day \(v)") }
        if let v = int(d, "Weekday") { parts.append(["Sun","Mon","Tue","Wed","Thu","Fri","Sat"][min(max(v,0),6)]) }
        if let h = int(d, "Hour"), let m = int(d, "Minute") { parts.append(CronSchedule.timeString(hour: h, minute: m)) }
        else if let h = int(d, "Hour") { parts.append("\(h):00") }
        return parts.isEmpty ? "calendar interval" : parts.joined(separator: " · ")
    }

    static func cronFromCalendar(_ d: [String: Any]) -> String {
        let minute = int(d, "Minute").map(String.init) ?? "0"
        let hour = int(d, "Hour").map(String.init) ?? "*"
        let dom = int(d, "Day").map(String.init) ?? "*"
        let month = int(d, "Month").map(String.init) ?? "*"
        let dow = int(d, "Weekday").map(String.init) ?? "*"
        return "\(minute) \(hour) \(dom) \(month) \(dow)"
    }
}

// MARK: - Health checks

public struct HealthIssue: Identifiable, Equatable {
    public enum Severity: String { case error, warning, info }
    public var id = UUID()
    public var severity: Severity
    public var title: String
    public var detail: String
    public var jobIDs: [UUID]
    /// Machine-actionable fix kind for one-click repair.
    public var fix: Fix?
    public enum Fix: Equatable {
        case disableJobs([UUID])
        case deleteJobs([UUID])
        case disableJob(UUID)
        case noFix
    }
}

public enum HealthChecker {
    public static func check(document: CrontabDocument) -> [HealthIssue] {
        var issues: [HealthIssue] = []
        let jobs = document.jobs
        let enabled = jobs.filter(\.isEnabled)
        let env = Dictionary(document.environments.map { ($0.name, $0.value) }, uniquingKeysWith: { a, _ in a })
        let pathDirs = (env["PATH"] ?? "/usr/local/bin:/usr/bin:/bin:/opt/homebrew/bin")
            .split(separator: ":").map(String.init)

        // Invalid / unparsable raw lines.
        let rawCount = document.lines.filter { if case .raw = $0 { return true }; return false }.count
        if rawCount > 0 {
            issues.append(HealthIssue(severity: .error, title: "\(rawCount) unrecognized line\(rawCount == 1 ? "" : "s")",
                                      detail: "Lines CronBar could not parse are preserved verbatim but cron may reject the whole file. Review them in the raw editor.",
                                      jobIDs: [], fix: .noFix))
        }

        // Duplicates: same schedule expression + command.
        var seen: [String: CronJob] = [:]
        for job in enabled {
            let key = "\(job.schedule.expression)|\(job.command)"
            if let first = seen[key] {
                issues.append(HealthIssue(severity: .warning, title: "Duplicate job",
                    detail: "“\(job.name)” duplicates “\(first.name)” (\(job.schedule.expression)). Both will run.",
                    jobIDs: [job.id], fix: .disableJob(job.id)))
            } else { seen[key] = job }
        }

        for job in enabled {
            // Never-fires schedules (e.g. Feb 31).
            if !job.schedule.isReboot && job.schedule.nextRun(after: Date()) == nil {
                issues.append(HealthIssue(severity: .error, title: "Never runs",
                    detail: "“\(job.name)” (\(job.schedule.expression)) has no occurrence in the next 5 years — check impossible dates like Feb 31.",
                    jobIDs: [job.id], fix: .noFix))
            }
            // Dead command.
            if let token = job.executableToken, !commandExists(token, pathDirs: pathDirs) {
                let detail: String
                if token.contains("/") {
                    // Absolute/$HOME paths bypass PATH — blame the missing file, not PATH.
                    detail = "“\(job.name)” calls `\(token)`, which does not exist on this Mac. It will fail every run until fixed — check the path, or the folder it lives in."
                } else {
                    detail = "“\(job.name)” calls `\(token)`, which is not in PATH (\(pathDirs.joined(separator: ":"))). It will fail every run until fixed."
                }
                issues.append(HealthIssue(severity: .warning, title: "Command not found",
                    detail: detail,
                    jobIDs: [job.id], fix: .disableJob(job.id)))
            }
            // Every-minute jobs without output redirection: mail flood risk.
            if job.schedule.minute.isAll && job.outputFile == nil && env["MAILTO"] == nil {
                issues.append(HealthIssue(severity: .info, title: "Chatty schedule, no output handling",
                    detail: "“\(job.name)” runs every minute with no output redirect and no MAILTO set — output goes to local mail. Consider `>> ~/logs/job.log 2>&1`.",
                    jobIDs: [job.id], fix: .noFix))
            }
            // Reboot jobs info.
            if job.schedule.isReboot {
                issues.append(HealthIssue(severity: .info, title: "Runs at boot",
                    detail: "“\(job.name)” uses @reboot. Note macOS may also run it via launchd RunAtLoad — avoid double-starting agents.",
                    jobIDs: [job.id], fix: .noFix))
            }
        }

        // Same command, overlapping: two enabled jobs same command within same minute-of-day pattern.
        var byCommand: [String: [CronJob]] = [:]
        for j in enabled { byCommand[j.command, default: []].append(j) }
        for (_, group) in byCommand where group.count > 1 {
            let needsCheck = group.filter { $0.schedule.expression != group[0].schedule.expression }
            if !needsCheck.isEmpty {
                issues.append(HealthIssue(severity: .info, title: "Same command scheduled multiple times",
                    detail: "“\(group[0].name)” appears \(group.count) times with different schedules. Fine if intentional — flagged so nothing runs twice by accident.",
                    jobIDs: group.map(\.id), fix: .noFix))
            }
        }

        // Output file parent missing.
        let fm = FileManager.default
        for job in enabled {
            if let out = job.outputFile {
                let expanded = expandShellPath(out)
                let dir = (expanded as NSString).deletingLastPathComponent
                if !dir.isEmpty && !fm.fileExists(atPath: dir) {
                    issues.append(HealthIssue(severity: .warning, title: "Log directory missing",
                        detail: "“\(job.name)” redirects to `\(out)` but `\(dir)` does not exist — cron will fail to launch it.",
                        jobIDs: [job.id], fix: .noFix))
                }
            }
        }
        return issues.sorted { order($0.severity) < order($1.severity) }
    }

    static func order(_ s: HealthIssue.Severity) -> Int {
        switch s { case .error: return 0; case .warning: return 1; case .info: return 2 }
    }

    /// Expand ~ and $HOME/${HOME} the way /bin/sh would when cron launches the job.
    static func expandShellPath(_ path: String) -> String {
        var p = path.replacingOccurrences(of: "${HOME}", with: NSHomeDirectory())
        p = p.replacingOccurrences(of: "$HOME", with: NSHomeDirectory())
        return (p as NSString).expandingTildeInPath
    }

    static func commandExists(_ token: String, pathDirs: [String]) -> Bool {
        let fm = FileManager.default
        let expanded = expandShellPath(token)
        if expanded.contains("/") {
            return fm.fileExists(atPath: expanded)
        }
        // Shell builtins / keywords cron's /bin/sh understands.
        let builtins: Set<String> = ["cd","echo","test","[","printf","export","umask","exec","eval","source",".","true","false","sleep","kill","wait"]
        if builtins.contains(token) { return true }
        for dir in pathDirs where !dir.isEmpty {
            if fm.isExecutableFile(atPath: "\(dir)/\(token)") { return true }
        }
        // Also accept anything resolvable in the current process PATH (dev convenience).
        if let path = ProcessInfo.processInfo.environment["PATH"] {
            for dir in path.split(separator: ":") where fm.isExecutableFile(atPath: "\(dir)/\(token)") { return true }
        }
        return false
    }
}
