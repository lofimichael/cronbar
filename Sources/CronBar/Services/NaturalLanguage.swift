import Foundation

/// Natural-language schedule parser — Cron's signature "type a sentence" creation,
/// translated to cron. Examples:
///   "every 15 min check mail"        -> */15 * * * *
///   "backup every day at 2am"        -> 0 2 * * *
///   "weekdays at 9:30am standup"     -> 30 9 * * 1-5
///   "every monday at 3pm cleanup"    -> 0 15 * * 1
///   "monthly on the 1st at 9am report" -> 0 9 1 * *
///   "at startup start agents"        -> @reboot
public enum NaturalLanguage {
    public struct Parsed: Equatable {
        public var schedule: CronSchedule
        public var command: String
        public var name: String
        public var remainder: String  // what was treated as the command text
    }

    static let weekdayWords: [(words: [String], value: Int)] = [
        (["sunday", "sun"], 0), (["monday", "mon"], 1), (["tuesday", "tue", "tues"], 2),
        (["wednesday", "wed"], 3), (["thursday", "thu", "thur", "thurs"], 4),
        (["friday", "fri"], 5), (["saturday", "sat"], 6),
    ]

    public static func parse(_ input: String) -> Parsed? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let lower = text.lowercased()
        var schedule: CronSchedule?
        var consumed: [Range<String.Index>] = []

        func mark(_ needle: String, in haystack: String) -> Range<String.Index>? {
            haystack.range(of: needle)
        }

        // --- Time of day: "at 9:30am", "at 2am", "at 14:00", times anywhere. ---
        var hourValue: Int?; var minuteValue: Int?
        if let m = try? NSRegularExpression(pattern: #"(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b"#) {
            let ns = lower as NSString
            if let hit = m.firstMatch(in: lower, range: NSRange(location: 0, length: ns.length)) {
                var h = (Int(ns.substring(with: hit.range(at: 1))) ?? 0)
                let mi = hit.range(at: 2).location == NSNotFound ? 0 : (Int(ns.substring(with: hit.range(at: 2))) ?? 0)
                let ap = ns.substring(with: hit.range(at: 3)).lowercased()
                if ap == "pm", h < 12 { h += 12 }
                if ap == "am", h == 12 { h = 0 }
                if (0...23).contains(h) { hourValue = h; minuteValue = mi
                    if let r = Range(hit.range, in: lower) { consumed.append(r) } }
            }
        }
        if hourValue == nil, let m = try? NSRegularExpression(pattern: #"\bat ([01]?\d|2[0-3]):([0-5]\d)\b"#) {
            let ns = lower as NSString
            if let hit = m.firstMatch(in: lower, range: NSRange(location: 0, length: ns.length)) {
                hourValue = (Int(ns.substring(with: hit.range(at: 1))) ?? 0); minuteValue = (Int(ns.substring(with: hit.range(at: 2))) ?? 0)
                if let r = Range(hit.range, in: lower) { consumed.append(r) }
            }
        }
        if hourValue == nil, lower.contains("midnight") { hourValue = 0; minuteValue = 0
            if let r = mark("midnight", in: lower) { consumed.append(r) } }
        if hourValue == nil, lower.contains("noon") { hourValue = 12; minuteValue = 0
            if let r = mark("noon", in: lower) { consumed.append(r) } }

        // --- Frequency patterns. ---
        var dowValues: Set<Int>?; var domValue: Int?; var monthValue: Int?
        var everyMinutes: Int?

        if lower.contains("weekday") || lower.contains("weekdays") {
            dowValues = [1,2,3,4,5]
            if let r = mark("weekdays", in: lower) ?? mark("weekday", in: lower) { consumed.append(r) }
        } else if lower.contains("weekend") {
            dowValues = [0,6]
            if let r = mark("weekends", in: lower) ?? mark("weekend", in: lower) { consumed.append(r) }
        } else if lower.contains("daily") || lower.contains("every day") {
            if let r = mark("daily", in: lower) ?? mark("every day", in: lower) { consumed.append(r) }
        } else if lower.contains("weekly") || lower.contains("every week") {
            // Weekly without a named day defaults to matching weekday-of-entry (Mon) — better: same day as today.
            dowValues = [Calendar.current.component(.weekday, from: Date()) - 1]
            if let r = mark("weekly", in: lower) ?? mark("every week", in: lower) { consumed.append(r) }
        } else if lower.contains("monthly") || lower.contains("every month") {
            domValue = 1
            if let r = mark("monthly", in: lower) ?? mark("every month", in: lower) { consumed.append(r) }
        } else if lower.contains("hourly") || lower.contains("every hour") {
            schedule = CronSchedule.parse("@hourly")
            if let r = mark("hourly", in: lower) ?? mark("every hour", in: lower) { consumed.append(r) }
        }

        // "every N minutes/mins/min" / "every N hours"
        if let m = try? NSRegularExpression(pattern: #"every\s+(\d+)\s*(minutes?|mins?|hours?|hrs?)\b"#) {
            let ns = lower as NSString
            if let hit = m.firstMatch(in: lower, range: NSRange(location: 0, length: ns.length)) {
                let n = (Int(ns.substring(with: hit.range(at: 1))) ?? 0)
                let unit = ns.substring(with: hit.range(at: 2))
                if unit.hasPrefix("min") || unit.hasPrefix("min") {
                    everyMinutes = max(1, min(n, 59))
                } else {
                    // every N hours -> minute 0, hour */N
                    let stepped = CronField(values: Set(stride(from: 0, through: 23, by: max(1, n))), minValue: 0, maxValue: 23, originalSpec: "*/\(n)")
                    schedule = CronSchedule(minute: CronField(values: [0], minValue: 0, maxValue: 59),
                                            hour: stepped, dayOfMonth: .all(min: 1, max: 31), month: .all(min: 1, max: 12), dayOfWeek: .all(min: 0, max: 6))
                }
                if let r = Range(hit.range, in: lower) { consumed.append(r) }
            }
        }
        if lower.contains("reboot") || lower.contains("startup") || lower.contains("at boot") || lower.contains("on login") {
            schedule = .reboot()
            for needle in ["reboot", "startup", "at boot", "on login"] {
                if let r = mark(needle, in: lower) { consumed.append(r) }
            }
        }

        // Named weekdays: "mondays", "on monday", "every tuesday".
        if dowValues == nil {
            var found: Set<Int> = []
            for (words, value) in weekdayWords {
                for w in words {
                    let variants = [w + "s", w]
                    for v in variants where lower.contains(v) {
                        found.insert(value)
                        if let r = mark(v, in: lower) { consumed.append(r) }
                        if let r = mark("on \(v)", in: lower) { consumed.append(r) }
                        if let r = mark("every \(v)", in: lower) { consumed.append(r) }
                    }
                }
            }
            if !found.isEmpty { dowValues = found }
        }

        // "on the 1st", "on day 15", "on the 15th".
        if domValue == nil, let m = try? NSRegularExpression(pattern: #"(?:on\s+(?:the\s+|day\s+)?|day\s+)(\d{1,2})(st|nd|rd|th)?\b"#) {
            let ns = lower as NSString
            if let hit = m.firstMatch(in: lower, range: NSRange(location: 0, length: ns.length)) {
                let d = (Int(ns.substring(with: hit.range(at: 1))) ?? 0)
                if (1...31).contains(d) { domValue = d
                    if let r = Range(hit.range, in: lower) { consumed.append(r) } }
            }
        }
        // Month names: "in january", "every january".
        let monthNames = ["january","february","march","april","may","june","july","august","september","october","november","december"]
        for (i, name) in monthNames.enumerated() {
            for v in [name, String(name.prefix(3))] where lower.contains(v) {
                monthValue = i + 1
                if let r = mark(v, in: lower) { consumed.append(r) }
                break
            }
            if monthValue != nil { break }
        }

        // "every minute"
        if lower.contains("every minute") {
            schedule = CronSchedule(minute: .all(min: 0, max: 59), hour: .all(min: 0, max: 23),
                                    dayOfMonth: .all(min: 1, max: 31), month: .all(min: 1, max: 12), dayOfWeek: .all(min: 0, max: 6))
            if let r = mark("every minute", in: lower) { consumed.append(r) }
        }

        // --- Build schedule when frequency pattern wasn't already complete. ---
        if schedule == nil {
            if let everyMinutes {
                schedule = CronSchedule(minute: CronField(values: Set(stride(from: 0, through: 59, by: everyMinutes)), minValue: 0, maxValue: 59, originalSpec: "*/\(everyMinutes)"),
                                        hour: .all(min: 0, max: 23), dayOfMonth: .all(min: 1, max: 31),
                                        month: .all(min: 1, max: 12), dayOfWeek: .all(min: 0, max: 6))
            } else {
                let h = hourValue ?? 0, mi = minuteValue ?? 0
                schedule = CronSchedule(
                    minute: CronField(values: [mi], minValue: 0, maxValue: 59),
                    hour: CronField(values: [h], minValue: 0, maxValue: 23),
                    dayOfMonth: domValue.map { CronField(values: [$0], minValue: 1, maxValue: 31) } ?? .all(min: 1, max: 31),
                    month: monthValue.map { CronField(values: [$0], minValue: 1, maxValue: 12) } ?? .all(min: 1, max: 12),
                    dayOfWeek: dowValues.map { CronField(values: $0, minValue: 0, maxValue: 6) } ?? .all(min: 0, max: 6))
            }
        } else if let hourValue, let minuteValue, !schedule!.isReboot {
            // Pinned time on macro-ish schedules (e.g. "hourly at :30" best-effort).
            schedule = schedule!.withFields(minute: CronField(values: [minuteValue], minValue: 0, maxValue: 59),
                                            hour: CronField(values: [hourValue], minValue: 0, maxValue: 23))
        }

        guard let finalSchedule = schedule else { return nil }

        // --- Remainder = command text (strip consumed schedule phrases + filler). ---
        var remainder = lower
        // Merge overlapping consumed ranges (e.g. "monday" inside "every monday"),
        // then remove from the END so earlier indices stay valid.
        let sortedRanges = consumed.sorted { $0.lowerBound < $1.lowerBound }
        var merged: [Range<String.Index>] = []
        for r in sortedRanges {
            if let last = merged.last, r.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, r.upperBound)
            } else { merged.append(r) }
        }
        for r in merged.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            remainder.removeSubrange(r)
        }
        let fillers = ["at", "on", "every", "schedule", "run", "remind", "please", "to", "the", "a", "an"]
        var tokens = remainder.split(separator: " ").map(String.init)
        // Leading filler strip only (keep meaningful words like "check mail").
        while let first = tokens.first, fillers.contains(first), tokens.count > 1 { tokens.removeFirst() }
        while let last = tokens.last, fillers.contains(last), tokens.count > 1 { tokens.removeLast() }
        let command = tokens.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !command.isEmpty else { return nil }
        return Parsed(schedule: finalSchedule, command: command, name: CronJob.derivedName(from: command), remainder: command)
    }
}

// MARK: - Templates

public struct CronTemplate: Identifiable, Sendable {
    public var id: String
    public var name: String
    public var detail: String
    public var expression: String
    /// Runnable command installed into the editor (real logic, tweaked paths welcome).
    public var commandPlaceholder: String
    public var tags: [String]
    public var symbol: String
    /// Plain-English outcome sentence shown on cards.
    public var summary: String
    /// Workshop category (Backups & sync, Cleanup, Developer, ...).
    public var category: String
    /// Inspectable shell script body shown in the Workshop detail view.
    public var script: String
    /// True when the job deletes/truncates files — UI flags it honestly.
    public var destructive: Bool

    public init(id: String, name: String, detail: String, expression: String, commandPlaceholder: String,
                tags: [String], symbol: String, summary: String = "", category: String = "General",
                script: String = "", destructive: Bool = false) {
        self.id = id; self.name = name; self.detail = detail; self.expression = expression
        self.commandPlaceholder = commandPlaceholder; self.tags = tags; self.symbol = symbol
        self.summary = summary.isEmpty ? detail : summary
        self.category = category; self.script = script; self.destructive = destructive
    }

    public var schedule: CronSchedule? { CronSchedule.parse(expression) }
    public var humanSchedule: String { schedule?.humanDescription ?? expression }

    public func makeJob() -> CronJob {
        let sched = schedule ?? CronSchedule.parse("@daily")!
        return CronJob(name: name, schedule: sched, command: commandPlaceholder, tags: tags, originalExpression: expression)
    }

    /// Back-compat alias: the bundled Workshop library lives in TemplateLibrary.swift.
    public static var builtins: [CronTemplate] { library }
}
