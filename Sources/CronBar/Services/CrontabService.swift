import Foundation

/// Talks to the real user crontab via `/usr/bin/crontab`, with automatic
/// timestamped backups before every write. Falls back to a local store file
/// when the system crontab is unreachable (sandboxed dev, demo mode) so the
/// app stays fully usable — the UI labels the active mode honestly.
@MainActor
public final class CrontabService: ObservableObject {
    public enum Mode: Equatable {
        case system      // reading/writing the real user crontab
        case localFile   // sandbox/demo store under Application Support
    }

    @Published public private(set) var mode: Mode = .system
    @Published public private(set) var lastError: String?

    public static let crontabBinary = "/usr/bin/crontab"

    public var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("CronBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public var localStoreURL: URL { supportDirectory.appendingPathComponent("crontab.local") }
    public var backupsDirectory: URL {
        let d = supportDirectory.appendingPathComponent("backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    /// Read the current crontab text. Returns (text, mode).
    public func load() -> (text: String, mode: Mode) {
        // Screenshot/demo hook: CRONBAR_DEMO=1 (or defaults forceDemo) forces the curated local demo crontab.
        if ProcessInfo.processInfo.environment["CRONBAR_DEMO"] == "1"
            || UserDefaults.standard.bool(forKey: "forceDemo") {
            mode = .localFile
            return (Self.demoCrontabText(), .localFile)
        }
        if let text = runCrontab(["-l"]) {
            mode = .system
            return (text, .system)
        }
        // crontab -l exits 1 with "no crontab for user" when none exists — that is
        // distinguishable from a sandbox/permission failure only by stderr.
        let probe = runCrontabDetailed(["-l"])
        if probe.stderr.contains("no crontab") {
            mode = .system
            return ("", .system)
        }
        if FileManager.default.fileExists(atPath: localStoreURL.path),
           let text = try? String(contentsOf: localStoreURL, encoding: .utf8) {
            mode = .localFile
            return (text, .localFile)
        }
        mode = .localFile
        return (Self.demoCrontabText(), .localFile)
    }

    /// Persist a document. Backs up the previous contents first (system mode).
    /// Returns true on success; `lastError` explains failures.
    @discardableResult
    public func save(_ document: CrontabDocument) -> Bool {
        let text = document.renderedText
        backupCurrentIfSystem()
        if mode == .system {
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent("cronbar-\(UUID().uuidString).cron")
            do {
                try text.write(to: tmp, atomically: true, encoding: .utf8)
            } catch {
                lastError = "Could not stage crontab: \(error.localizedDescription)"
                return false
            }
            defer { try? FileManager.default.removeItem(at: tmp) }
            let result = runCrontabDetailed([tmp.path])
            if result.exitCode == 0 {
                lastError = nil
                return true
            }
            lastError = "crontab rejected the file (\(result.exitCode)): \(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))"
            return false
        } else {
            do {
                try text.write(to: localStoreURL, atomically: true, encoding: .utf8)
                lastError = nil
                return true
            } catch {
                lastError = "Could not save local crontab: \(error.localizedDescription)"
                return false
            }
        }
    }

    /// Clear the crontab (after backup). Used by Reset.
    @discardableResult
    public func clear() -> Bool {
        backupCurrentIfSystem()
        if mode == .system {
            let r = runCrontabDetailed(["-r"])
            if r.exitCode == 0 { lastError = nil; return true }
            lastError = "crontab -r failed: \(r.stderr)"
            return false
        }
        try? "".write(to: localStoreURL, atomically: true, encoding: .utf8)
        return true
    }

    /// Promote the local store into the real system crontab.
    @discardableResult
    public func installLocalToSystem(_ document: CrontabDocument) -> Bool {
        let previous = mode
        mode = .system
        let ok = save(document)
        if !ok { mode = previous }
        return ok
    }

    // MARK: Backups

    public struct Backup: Identifiable, Comparable {
        public var id: String { url.path }
        public var url: URL
        public var date: Date
        public var size: Int
        public static func < (a: Backup, b: Backup) -> Bool { a.date < b.date }
    }

    public func listBackups() -> [Backup] {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: backupsDirectory, includingPropertiesForKeys: [.creationDateKey, .fileSizeKey]) else { return [] }
        return files.compactMap { url -> Backup? in
            guard let vals = try? url.resourceValues(forKeys: [.creationDateKey, .fileSizeKey]) else { return nil }
            return Backup(url: url, date: vals.creationDate ?? .distantPast, size: vals.fileSize ?? 0)
        }.sorted(by: >)
    }

    public func backupText(_ backup: Backup) -> String? {
        try? String(contentsOf: backup.url, encoding: .utf8)
    }

    private func backupCurrentIfSystem() {
        guard mode == .system, let current = runCrontab(["-l"]), !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let url = backupsDirectory.appendingPathComponent("crontab-\(stamp).bak")
        try? current.write(to: url, atomically: true, encoding: .utf8)
    }

    // MARK: Process plumbing

    struct DetailedResult { var exitCode: Int32; var stdout: String; var stderr: String }

    func runCrontab(_ args: [String]) -> String? {
        let r = runCrontabDetailed(args)
        return r.exitCode == 0 ? r.stdout : nil
    }

    func runCrontabDetailed(_ args: [String]) -> DetailedResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: Self.crontabBinary)
        p.arguments = args
        let outPipe = Pipe(), errPipe = Pipe()
        p.standardOutput = outPipe; p.standardError = errPipe
        do { try p.run() } catch { return DetailedResult(exitCode: -1, stdout: "", stderr: error.localizedDescription) }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return DetailedResult(exitCode: p.terminationStatus,
                              stdout: String(data: outData, encoding: .utf8) ?? "",
                              stderr: String(data: errData, encoding: .utf8) ?? "")
    }

    /// Demo crontab used on first launch in local mode. Clearly labeled.
    public static func demoCrontabText() -> String {
        """
        # CronBar demo crontab — replace with your own jobs anytime.
        # cronbar:tags demo
        PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin
        MAILTO=you@example.com

        # Daily backup of Documents
        # cronbar:tags backup, demo
        0 2 * * * /usr/bin/tar -czf ~/backups/documents-$(date +\\%Y\\%m\\%d).tgz ~/Documents

        # Weekday morning brief
        30 8 * * 1-5 /usr/local/bin/morning-brief.sh

        # Every 15 minutes: check mail queue
        */15 * * * * /usr/bin/fetchmail -q

        # Weekly cleanup, Sundays at 3am
        0 3 * * 0 /usr/local/bin/weekly-cleanup.sh >> ~/logs/cleanup.log 2>&1

        # Monthly report on the 1st
        0 9 1 * * /opt/homebrew/bin/report --monthly

        # Run backup check at login
        @reboot /usr/local/bin/start-agents.sh

        """
    }
}
