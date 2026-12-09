import Foundation

// MARK: - CronJob

/// A single crontab entry. `isEnabled == false` means the line is commented out in the file.
public struct CronJob: Identifiable, Equatable, Sendable {
    public var id: UUID
    /// Display name (from the preceding comment block, or derived from the command).
    public var name: String
    public var schedule: CronSchedule
    public var command: String
    public var isEnabled: Bool
    /// Comment lines attached above this job (without the leading `#`).
    public var commentLines: [String]
    /// Free-form tags (stored as `# cronbar:tags a, b` metadata comment; never affects cron).
    public var tags: [String]
    /// Original schedule token when unedited (e.g. `@daily`, `0 9 * * 1-5`).
    public var originalExpression: String?

    public init(id: UUID = UUID(), name: String, schedule: CronSchedule, command: String,
                isEnabled: Bool = true, commentLines: [String] = [], tags: [String] = [],
                originalExpression: String? = nil) {
        self.id = id; self.name = name; self.schedule = schedule; self.command = command
        self.isEnabled = isEnabled; self.commentLines = commentLines; self.tags = tags
        self.originalExpression = originalExpression
    }

    /// Line to write to the crontab, preserving the original schedule token when untouched.
    public var crontabLine: String {
        let expr: String
        if let orig = originalExpression, CronSchedule.parse(orig)?.expression == schedule.expression || orig == schedule.expression {
            expr = orig
        } else {
            expr = schedule.expression
        }
        let line = "\(expr) \(command)"
        return isEnabled ? line : "# \(line)"
    }

    /// True when the schedule text differs from what was parsed (i.e. the job was edited).
    public var isScheduleModified: Bool {
        guard let orig = originalExpression else { return true }
        return orig != schedule.expression
    }

    public func withSchedule(_ s: CronSchedule) -> CronJob {
        var j = self; j.schedule = s; return j
    }

    /// First executable token of the command (for existence checks), skipping env assignments.
    public var executableToken: String? {
        let tokens = command.split(separator: " ").map(String.init)
        for t in tokens {
            if t.contains("=") && !t.hasPrefix("/") && !t.hasPrefix(".") { continue } // VAR=val prefix
            if t == "cd" || t == "env" { continue }
            return t
        }
        return tokens.first
    }

    /// Output redirection target if the command writes to a file (`> path`, `>> path`).
    public var outputFile: String? {
        let parts = command.split(separator: " ").map(String.init)
        for (i, p) in parts.enumerated() {
            if (p == ">" || p == ">>"), i + 1 < parts.count { return parts[i + 1] }
            if p.hasPrefix(">>"), p.count > 2 { return String(p.dropFirst(2)) }
            if p.hasPrefix(">"), p.count > 1, !p.hasPrefix(">&") { return String(p.dropFirst(1)) }
        }
        return nil
    }

    public var nextRun: Date? { schedule.nextRun(after: Date()) }
    public var lastRun: Date? { schedule.previousRun(before: Date()) }

    public static func derivedName(from command: String) -> String {
        guard let token = command.split(separator: " ").first.map(String.init) else { return "Untitled job" }
        let base = (token as NSString).lastPathComponent
        return base.isEmpty ? token : base
    }
}

// MARK: - CrontabDocument

/// Lossless representation of a crontab file: every line round-trips verbatim
/// unless its job was edited.
public struct CrontabDocument: Equatable, Sendable {
    public enum Line: Equatable, Sendable {
        case blank
        case comment(String)          // full comment text including '#'
        case environment(name: String, value: String, raw: String)
        case job(CronJob)
        case raw(String)              // anything unrecognized (preserved verbatim)
    }

    public var lines: [Line]
    public init(lines: [Line] = []) { self.lines = lines }

    public var jobs: [CronJob] {
        lines.compactMap { if case .job(let j) = $0 { return j }; return nil }
    }

    public var environments: [(name: String, value: String)] {
        lines.compactMap { if case .environment(let n, let v, _) = $0 { return (n, v) }; return nil }
    }

    public var renderedText: String {
        lines.map { line -> String in
            switch line {
            case .blank: return ""
            case .comment(let c): return c
            case .environment(_, _, let raw): return raw
            case .job(let j): return jobLines(j).joined(separator: "\n")
            case .raw(let r): return r
            }
        }.joined(separator: "\n") + "\n"
    }

    func jobLines(_ job: CronJob) -> [String] {
        var out: [String] = []
        for c in job.commentLines where !isCronBarMetadata(c) {
            out.append(c.hasPrefix("#") ? c : "# \(c)")
        }
        if !job.tags.isEmpty {
            out.append("# cronbar:tags \(job.tags.joined(separator: ", "))")
        }
        out.append(job.crontabLine)
        return out
    }

    static func parse(_ text: String) -> CrontabDocument {
        var doc = CrontabDocument()
        var pendingComments: [String] = []
        var pendingTags: [String] = []
        let rawLines = text.components(separatedBy: "\n")
        for (idx, rawLine) in rawLines.enumerated() {
            let isLast = idx == rawLines.count - 1
            if isLast && rawLine.isEmpty { break } // trailing newline artifact
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                doc.lines.append(.blank); pendingComments = []; pendingTags = []; continue
            }
            if line.hasPrefix("#") {
                // Disabled job? "# 0 9 * * * cmd" or "#0 9 * * * cmd"
                let uncommented = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
                if let job = parseJobLine(uncommented, enabled: false, comments: pendingComments, tags: pendingTags) {
                    doc.lines.append(.job(job)); pendingComments = []; pendingTags = []
                } else {
                    if let tags = parseTagsMetadata(line) { pendingTags = tags }
                    else { pendingComments.append(line) }
                }
                continue
            }
            if let env = parseEnvLine(line) {
                doc.lines.append(.environment(name: env.0, value: env.1, raw: rawLine))
                pendingComments = []; pendingTags = []; continue
            }
            if let job = parseJobLine(line, enabled: true, comments: pendingComments, tags: pendingTags) {
                doc.lines.append(.job(job)); pendingComments = []; pendingTags = []; continue
            }
            doc.lines.append(.raw(rawLine))
            pendingComments = []; pendingTags = []
        }
        // Trailing pending comments are preserved.
        for c in pendingComments { doc.lines.append(.comment(c)) }
        if !pendingTags.isEmpty { doc.lines.append(.comment("# cronbar:tags \(pendingTags.joined(separator: ", "))")) }
        return doc
    }

    static func parseJobLine(_ line: String, enabled: Bool, comments: [String], tags: [String]) -> CronJob? {
        let t = line.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("@") {
            let parts = t.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true).map(String.init)
            guard parts.count == 2, CronSchedule.parse(parts[0]) != nil else { return nil }
            let schedule = CronSchedule.parse(parts[0])!
            return makeJob(schedule: schedule, expression: parts[0], command: parts[1], enabled: enabled, comments: comments, tags: tags)
        }
        let fields = t.split(separator: " ", maxSplits: 5, omittingEmptySubsequences: true).map(String.init)
        guard fields.count == 6 else { return nil }
        let expr = fields[0...4].joined(separator: " ")
        guard let schedule = CronSchedule.parse(expr) else { return nil }
        return makeJob(schedule: schedule, expression: expr, command: fields[5], enabled: enabled, comments: comments, tags: tags)
    }

    static func makeJob(schedule: CronSchedule, expression: String, command: String, enabled: Bool, comments: [String], tags: [String]) -> CronJob {
        let displayComments = comments.map { String($0.dropFirst()).trimmingCharacters(in: .whitespaces) }
        let name = displayComments.first(where: { !$0.isEmpty }) ?? CronJob.derivedName(from: command)
        return CronJob(name: name, schedule: schedule, command: command, isEnabled: enabled,
                       commentLines: comments, tags: tags, originalExpression: expression)
    }

    static func parseEnvLine(_ line: String) -> (String, String)? {
        guard let eq = line.firstIndex(of: "=") else { return nil }
        let name = String(line[line.startIndex..<eq]).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }),
              name.first?.isLetter == true || name.first == "_" else { return nil }
        var value = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
        if (value.hasPrefix("\"") && value.hasSuffix("\"")) || (value.hasPrefix("'") && value.hasSuffix("'")) {
            value = String(value.dropFirst().dropLast())
        }
        return (name, value)
    }

    static func parseTagsMetadata(_ comment: String) -> [String]? {
        let prefix = "# cronbar:tags"
        guard comment.hasPrefix(prefix) else { return nil }
        let rest = String(comment.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        return rest.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    func isCronBarMetadata(_ comment: String) -> Bool {
        CrontabDocument.parseTagsMetadata(comment.hasPrefix("#") ? comment : "# \(comment)") != nil
    }

    // MARK: Mutations (return new document; jobs keep stable IDs by line position)

    public func replacingJob(_ job: CronJob) -> CrontabDocument {
        var doc = self
        for i in doc.lines.indices {
            if case .job(let existing) = doc.lines[i], existing.id == job.id {
                doc.lines[i] = .job(job); break
            }
        }
        return doc
    }

    public func removingJobs(ids: Set<UUID>) -> CrontabDocument {
        var doc = self
        doc.lines.removeAll { if case .job(let j) = $0 { return ids.contains(j.id) }; return false }
        return doc
    }

    public func appendingJob(_ job: CronJob) -> CrontabDocument {
        var doc = self
        if case .blank = doc.lines.last { doc.lines.removeLast() }
        doc.lines.append(.job(job))
        doc.lines.append(.blank)
        return doc
    }
}

// MARK: - History

public struct HistoryEntry: Identifiable, Equatable, Sendable {
    public enum Source: String, Sendable, Codable, Hashable { case runNow = "run-now"; case systemLog = "system-log"; case scheduled = "scheduled" }
    public var id: UUID
    public var jobID: UUID?
    public var jobName: String
    public var command: String
    public var startedAt: Date
    public var finishedAt: Date?
    public var exitCode: Int32?
    public var output: String?
    public var source: Source

    public var duration: TimeInterval? {
        guard let f = finishedAt else { return nil }
        return f.timeIntervalSince(startedAt)
    }
    public var succeeded: Bool? { exitCode.map { $0 == 0 } }
}

extension HistoryEntry: Codable {
    enum CodingKeys: String, CodingKey { case id, jobID, jobName, command, startedAt, finishedAt, exitCode, output, source }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        jobID = try c.decodeIfPresent(UUID.self, forKey: .jobID)
        jobName = try c.decode(String.self, forKey: .jobName)
        command = try c.decode(String.self, forKey: .command)
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        finishedAt = try c.decodeIfPresent(Date.self, forKey: .finishedAt)
        exitCode = try c.decodeIfPresent(Int32.self, forKey: .exitCode)
        output = try c.decodeIfPresent(String.self, forKey: .output)
        source = try c.decode(Source.self, forKey: .source)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encodeIfPresent(jobID, forKey: .jobID)
        try c.encode(jobName, forKey: .jobName); try c.encode(command, forKey: .command)
        try c.encode(startedAt, forKey: .startedAt); try c.encodeIfPresent(finishedAt, forKey: .finishedAt)
        try c.encodeIfPresent(exitCode, forKey: .exitCode); try c.encodeIfPresent(output, forKey: .output)
        try c.encode(source, forKey: .source)
    }
}

extension HistoryEntry: Hashable {}

extension LaunchAgentInfo: Hashable {}

// MARK: - LaunchAgent (mirror view)

public struct LaunchAgentInfo: Identifiable, Sendable {
    public var id: String { label }
    public var label: String
    public var path: String
    public var program: String
    public var arguments: [String]
    public var runAtLoad: Bool
    public var startInterval: Int?
    public var calendarDescriptions: [String]   // human + cron-ish
    public var calendarCronEquivalents: [String]
    public var isLoaded: Bool
}

extension CronJob {
    /// Lossless-ish LaunchAgent plist for this job (best-effort inverse mapping).
    public func launchAgentPlist(label: String) -> String {
        let args = command.split(separator: " ").map(String.init)
        let prog = args.first ?? "/bin/sh"
        let rest = Array(args.dropFirst())
        func xmlEsc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        }
        var cal = ""
        if let h = schedule.hour.singleValue, let m = schedule.minute.singleValue {
            cal += "    <key>Minute</key><integer>\(m)</integer>\n    <key>Hour</key><integer>\(h)</integer>\n"
            if let d = schedule.dayOfWeek.singleValue { cal += "    <key>Weekday</key><integer>\(d)</integer>\n" }
            if let d = schedule.dayOfMonth.singleValue { cal += "    <key>Day</key><integer>\(d)</integer>\n" }
            if let mo = schedule.month.singleValue { cal += "    <key>Month</key><integer>\(mo)</integer>\n" }
        }
        let calBlock = cal.isEmpty ? "" : "  <key>StartCalendarInterval</key>\n  <dict>\n\(cal)  </dict>\n"
        let argsXML = ([prog] + rest).map { "    <string>\(xmlEsc($0))</string>" }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://wwwold.example.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>Label</key><string>\(xmlEsc(label))</string>
          <key>ProgramArguments</key>
          <array>
        \(argsXML)
          </array>
        \(calBlock)  <key>RunAtLoad</key><false/>
        </dict>
        </plist>
        """
    }
}
