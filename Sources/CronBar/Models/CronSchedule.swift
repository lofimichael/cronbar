import Foundation

// MARK: - CronField

/// One field of a 5-field cron expression (minute, hour, day-of-month, month, day-of-week).
/// Stores the expanded value set plus enough shape info to regenerate a canonical spec.
public struct CronField: Equatable, Hashable, Sendable {
    public var values: Set<Int>
    public let minValue: Int
    public let maxValue: Int
    /// Original token as parsed ("*", "*/15", "1-5", "jan", ...). nil when synthesized.
    public var originalSpec: String?

    public init(values: Set<Int>, minValue: Int, maxValue: Int, originalSpec: String? = nil) {
        self.values = values
        self.minValue = minValue
        self.maxValue = maxValue
        self.originalSpec = originalSpec
    }

    public static func all(min: Int, max: Int) -> CronField {
        CronField(values: Set(min...max), minValue: min, maxValue: max, originalSpec: "*")
    }

    public var isAll: Bool { values.count == (maxValue - minValue + 1) }
    public var isSingle: Bool { values.count == 1 }
    public var singleValue: Int? { isSingle ? values.first : nil }

    /// Canonical spec string. Preserves the original token when values are unchanged
    /// from parse time; otherwise regenerates the tightest equivalent form.
    public var spec: String {
        if isAll { return "*" }
        if let s = singleValue { return "\(s)" }
        let sorted = values.sorted()
        // Arithmetic progression with step >= 2 over a contiguous run -> range/step form.
        if sorted.count >= 3 {
            let step = sorted[1] - sorted[0]
            if step >= 2, zip(sorted, sorted.dropFirst()).allSatisfy({ $1 - $0 == step }) {
                if sorted.first == minValue {
                    // Only use */step when it regenerates the same set.
                    if Set(stride(from: minValue, through: maxValue, by: step)) == values {
                        return "*/\(step)"
                    }
                }
                return "\(sorted.first!)-\(sorted.last!)/\(step)"
            }
        }
        // Compress consecutive runs into ranges, comma-join the rest.
        var parts: [String] = []
        var start = sorted[0], prev = sorted[0]
        func flush() { parts.append(start == prev ? "\(start)" : "\(start)-\(prev)") }
        for v in sorted.dropFirst() {
            if v == prev + 1 { prev = v } else { flush(); start = v; prev = v }
        }
        flush()
        return parts.joined(separator: ",")
    }

    /// Spec to emit when this field was edited (never "*"-preserve stale tokens).
    public var editedSpec: String { spec }

    public func matches(_ value: Int) -> Bool { values.contains(value) }
}

// MARK: - CronSchedule

/// A parsed cron schedule: either a standard 5-field expression or a macro (@daily, @reboot, ...).
public struct CronSchedule: Equatable, Sendable {
    public var minute: CronField
    public var hour: CronField
    public var dayOfMonth: CronField
    public var month: CronField
    public var dayOfWeek: CronField
    /// Macro name when parsed from / expressed as @daily etc. (lower-cased, with @).
    public var macro: String?
    /// True for @reboot — no calendar occurrence.
    public var isReboot: Bool { macro == "@reboot" }

    public static let macros: [String: String] = [
        "@yearly": "0 0 1 1 *", "@annually": "0 0 1 1 *",
        "@monthly": "0 0 1 * *", "@weekly": "0 0 * * 0",
        "@daily": "0 0 * * *", "@midnight": "0 0 * * *",
        "@hourly": "0 * * * *",
    ]

    public init(minute: CronField, hour: CronField, dayOfMonth: CronField, month: CronField, dayOfWeek: CronField, macro: String? = nil) {
        self.minute = minute; self.hour = hour; self.dayOfMonth = dayOfMonth
        self.month = month; self.dayOfWeek = dayOfWeek; self.macro = macro
    }

    public static func reboot() -> CronSchedule {
        CronSchedule(minute: .all(min: 0, max: 59), hour: .all(min: 0, max: 23),
                     dayOfMonth: .all(min: 1, max: 31), month: .all(min: 1, max: 12),
                     dayOfWeek: .all(min: 0, max: 6), macro: "@reboot")
    }

    // MARK: Parsing

    /// Parse a 5-field expression or a macro. Returns nil on malformed input.
    public static func parse(_ text: String) -> CronSchedule? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("@") {
            let key = trimmed.lowercased()
            if key == "@reboot" { return reboot() }
            guard let expanded = macros[key] else { return nil }
            var s = parse(expanded); s?.macro = key; return s
        }
        let parts = trimmed.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard parts.count == 5 else { return nil }
        guard let m = parseField(parts[0], min: 0, max: 59),
              let h = parseField(parts[1], min: 0, max: 23),
              let dom = parseField(parts[2], min: 1, max: 31),
              let mon = parseField(parts[3], min: 1, max: 12, names: monthNames),
              var dow = parseField(parts[4], min: 0, max: 7, names: dowNames, sundaySeven: true)
        else { return nil }
        // Sunday may be written 7; a full 0...6 set is "*" (must count as unrestricted
        // for the dom/dow OR rule and for "*" regeneration).
        if dow.values == Set(0...6) {
            dow = CronField(values: dow.values, minValue: 0, maxValue: 6, originalSpec: dow.originalSpec)
        }
        return CronSchedule(minute: m, hour: h, dayOfMonth: dom, month: mon, dayOfWeek: dow)
    }

    public static let monthNames: [String] = ["jan","feb","mar","apr","may","jun","jul","aug","sep","oct","nov","dec"]
    public static let dowNames: [String] = ["sun","mon","tue","wed","thu","fri","sat"]

    static func parseField(_ spec: String, min: Int, max: Int, names: [String] = [], sundaySeven: Bool = false) -> CronField? {
        var result = Set<Int>()
        for part in spec.split(separator: ",", omittingEmptySubsequences: false) {
            let p = String(part)
            guard !p.isEmpty else { return nil }
            var base = p
            var step = 1
            var hasStep = false
            if let slash = p.firstIndex(of: "/") {
                hasStep = true
                base = String(p[p.startIndex..<slash])
                guard let s = Int(p[p.index(after: slash)...]), s >= 1 else { return nil }
                step = s
            }
            let lo: Int, hi: Int
            if base == "*" {
                lo = min; hi = max
            } else if let dash = base.firstIndex(of: "-") {
                guard let a = resolve(String(base[base.startIndex..<dash]), names: names, min: min, max: max),
                      let b = resolve(String(base[base.index(after: dash)...]), names: names, min: min, max: max),
                      a <= b else { return nil }
                lo = a; hi = b
            } else {
                guard let v = resolve(base, names: names, min: min, max: max) else { return nil }
                if hasStep { lo = v; hi = max } else { lo = v; hi = v }
            }
            guard lo >= min, hi <= max, lo <= hi else { return nil }
            var v = lo
            while v <= hi {
                result.insert(sundaySeven && v == 7 ? 0 : v)
                v += step
            }
        }
        guard !result.isEmpty else { return nil }
        return CronField(values: result, minValue: min, maxValue: max, originalSpec: spec)
    }

    static func resolve(_ token: String, names: [String], min: Int, max: Int) -> Int? {
        let t = token.lowercased()
        if let i = names.firstIndex(of: t) {
            return t.count == 3 && !names.isEmpty && names == monthNames ? i + 1 : i
        }
        // Accept 3-letter prefixes of names.
        if t.count >= 3, let hit = names.first(where: { $0.hasPrefix(String(t.prefix(3))) }) {
            let i = names.firstIndex(of: hit)!
            return names == monthNames ? i + 1 : i
        }
        return Int(t)
    }

    // MARK: Generation

    /// Edited expression. Clears macro when fields no longer match the macro expansion.
    public var expression: String {
        if isReboot { return "@reboot" }
        let fields = [minute.spec, hour.spec, dayOfMonth.spec, month.spec, dayOfWeek.spec]
        if let m = macro, let expanded = Self.macros[m],
           let s = CronSchedule.parse(expanded),
           [s.minute,s.hour,s.dayOfMonth,s.month,s.dayOfWeek].map(\.values) == [minute,hour,dayOfMonth,month,dayOfWeek].map(\.values) {
            return m
        }
        return fields.joined(separator: " ")
    }

    public func withFields(minute: CronField? = nil, hour: CronField? = nil, dom: CronField? = nil, month: CronField? = nil, dow: CronField? = nil) -> CronSchedule {
        var c = self
        if let minute { c.minute = minute }
        if let hour { c.hour = hour }
        if let dom { c.dayOfMonth = dom }
        if let month { c.month = month }
        if let dow { c.dayOfWeek = dow }
        if c.macro != nil && !c.isReboot { c.macro = nil }
        return c
    }

    // MARK: Drag semantics

    /// Reschedule as if the job's occurrence block were dragged to `hour:minute`,
    /// optionally shifted by `weekdayDelta` days (calendar column drag).
    /// - Fixed minute/hour fields move to the drop time.
    /// - Wildcard/step fields are pinned to the drop time (documented behavior).
    /// - A fixed day-of-week set shifts by the delta; "*" stays daily.
    public func dragged(toHour dropHour: Int, minute dropMinute: Int, weekdayDelta: Int = 0) -> CronSchedule {
        if isReboot { return self }
        var c = withFields(
            minute: CronField(values: [dropMinute], minValue: 0, maxValue: 59),
            hour: CronField(values: [dropHour], minValue: 0, maxValue: 23)
        )
        c.macro = nil
        if weekdayDelta != 0 && !c.dayOfWeek.isAll {
            let shifted = Set(c.dayOfWeek.values.map { (($0 + weekdayDelta) % 7 + 7) % 7 })
            c.dayOfWeek = CronField(values: shifted, minValue: 0, maxValue: 6)
        }
        return c
    }

    // MARK: Matching & next runs

    /// Standard cron day rule: when both dom and dow are restricted, a day matches
    /// when EITHER matches. When one is `*`, the other governs.
    public func dayMatches(_ date: Date, calendar: Calendar) -> Bool {
        let comps = calendar.dateComponents([.day, .month, .weekday], from: date)
        guard let day = comps.day, let month = comps.month, let weekday = comps.weekday else { return false }
        guard self.month.matches(month) else { return false }
        let dowValue = weekday - 1 // Calendar: 1 = Sunday -> cron: 0
        let domRestricted = !dayOfMonth.isAll
        let dowRestricted = !dayOfWeek.isAll
        let domHit = dayOfMonth.matches(day)
        let dowHit = dayOfWeek.matches(dowValue)
        if domRestricted && dowRestricted { return domHit || dowHit }
        if domRestricted { return domHit }
        if dowRestricted { return dowHit }
        return true
    }

    /// Next `count` fire times strictly after `after`. Empty for @reboot or impossible schedules.
    public func nextRuns(after: Date, count: Int = 5, calendar: Calendar = .current) -> [Date] {
        if isReboot || count <= 0 { return [] }
        var results: [Date] = []
        let hours = hour.values.sorted(), minutes = minute.values.sorted()
        guard !hours.isEmpty, !minutes.isEmpty else { return [] }
        // Day-stepping search up to ~5 years (covers Feb 29 cycles).
        var day = calendar.startOfDay(for: after)
        for _ in 0..<(366 * 5) {
            if dayMatches(day, calendar: calendar) {
                for h in hours {
                    for m in minutes {
                        var comps = calendar.dateComponents([.year, .month, .day], from: day)
                        comps.hour = h; comps.minute = m; comps.second = 0
                        if let candidate = calendar.date(from: comps), candidate > after {
                            results.append(candidate)
                            if results.count >= count { return results }
                        }
                    }
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return results
    }

    public func nextRun(after: Date, calendar: Calendar = .current) -> Date? {
        nextRuns(after: after, count: 1, calendar: calendar).first
    }

    /// Most recent fire time at or before `date` (within ~5 years back). Nil for @reboot.
    public func previousRun(before date: Date, calendar: Calendar = .current) -> Date? {
        if isReboot { return nil }
        let hours = hour.values.sorted(by: >), minutes = minute.values.sorted(by: >)
        var day = calendar.startOfDay(for: date)
        for _ in 0..<(366 * 5) {
            if dayMatches(day, calendar: calendar) {
                for h in hours {
                    for m in minutes {
                        var comps = calendar.dateComponents([.year, .month, .day], from: day)
                        comps.hour = h; comps.minute = m; comps.second = 0
                        if let candidate = calendar.date(from: comps), candidate <= date {
                            return candidate
                        }
                    }
                }
            }
            guard let prev = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return nil
    }

    /// All fire times in [start, end) — used by the calendar grid. Capped for safety.
    public func occurrences(in range: ClosedRange<Date>, calendar: Calendar = .current) -> [Date] {
        if isReboot { return [] }
        var results: [Date] = []
        let hours = hour.values.sorted(), minutes = minute.values.sorted()
        var day = calendar.startOfDay(for: range.lowerBound)
        let lastDay = calendar.startOfDay(for: range.upperBound)
        var guardDays = 0
        while day <= lastDay && guardDays < 400 {
            guardDays += 1
            if dayMatches(day, calendar: calendar) {
                for h in hours {
                    for m in minutes {
                        var comps = calendar.dateComponents([.year, .month, .day], from: day)
                        comps.hour = h; comps.minute = m; comps.second = 0
                        if let c = calendar.date(from: comps), range.contains(c) {
                            results.append(c)
                            if results.count > 5000 { return results }
                        }
                    }
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return results
    }

    // MARK: Human description

    public var humanDescription: String {
        if isReboot { return "At startup" }
        if let m = macro {
            switch m {
            case "@hourly": return "Every hour at minute \(minute.singleValue ?? 0)"
            case "@daily", "@midnight": return "Every day at \(Self.timeString(hour: hour.singleValue ?? 0, minute: minute.singleValue ?? 0))"
            case "@weekly": return "Weekly on Sundays at \(Self.timeString(hour: hour.singleValue ?? 0, minute: minute.singleValue ?? 0))"
            case "@monthly": return "Monthly on day \(dayOfMonth.singleValue ?? 1) at \(Self.timeString(hour: hour.singleValue ?? 0, minute: minute.singleValue ?? 0))"
            case "@yearly", "@annually":
                let mo = month.singleValue.flatMap { (1...12).contains($0) ? Self.monthNames[$0 - 1].capitalized : "\($0)" } ?? "?"
                return "Yearly on \(mo) \(dayOfMonth.singleValue ?? 1) at \(Self.timeString(hour: hour.singleValue ?? 0, minute: minute.singleValue ?? 0))"
            default: break
            }
        }
        return describeFields()
    }

    private func describeFields() -> String {
        let timePart: String
        let minuteStep: Int? = {
            let vals = minute.values.sorted()
            guard vals.count >= 2, vals.first == 0 else { return nil }
            let step = vals[1] - vals[0]
            guard step >= 2, Set(stride(from: 0, through: 59, by: step)) == minute.values else { return nil }
            return step
        }()
        if hour.isAll && minute.isAll {
            timePart = "every minute"
        } else if hour.isAll, let step = minuteStep {
            timePart = "every \(step) minutes"
        } else if hour.isAll {
            timePart = "at minute \(minute.spec) of every hour"
        } else if minute.isAll {
            timePart = "every minute during hour\(hour.values.count == 1 ? "" : "s") \(hour.spec)"
        } else {
            let hs = hour.values.sorted().map { Self.timeString(hour: $0, minute: minute.singleValue ?? 0) }
            if hour.isSingle, minute.isSingle {
                timePart = "at \(hs[0])"
            } else if minute.isSingle {
                timePart = "at \(hs.joined(separator: ", "))"
            } else {
                timePart = "at minutes \(minute.spec), hours \(hour.spec)"
            }
        }
        // Day phrasing.
        let domR = !dayOfMonth.isAll, dowR = !dayOfWeek.isAll
        let dayPart: String
        if domR && dowR {
            dayPart = "on day-of-month \(dayOfMonth.spec) or on \(Self.weekdayList(dayOfWeek))"
        } else if domR {
            let months = month.isAll ? "" : " in \(month.values.sorted().map { (1...12).contains($0) ? Self.monthNames[$0-1].capitalized : "\($0)" }.joined(separator: ", "))"
            dayPart = "on day \(dayOfMonth.spec)\(months)"
        } else if dowR {
            dayPart = "on \(Self.weekdayList(dayOfWeek))"
        } else if !month.isAll {
            dayPart = "in \(month.values.sorted().map { (1...12).contains($0) ? Self.monthNames[$0-1].capitalized : "\($0)" }.joined(separator: ", "))"
        } else {
            dayPart = "every day"
        }
        let core = "\(timePart.capitalizingFirstLetter) \(dayPart)"
        if domR && dowR && !month.isAll {
            return core + " in \(month.values.sorted().map { (1...12).contains($0) ? Self.monthNames[$0-1].capitalized : "\($0)" }.joined(separator: ", "))"
        }
        return core
    }

    static func weekdayList(_ f: CronField) -> String {
        if Set(f.values) == [1,2,3,4,5] { return "weekdays (Mon–Fri)" }
        if Set(f.values) == [0,6] { return "weekends (Sat–Sun)" }
        let names = ["Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"]
        return f.values.sorted().compactMap { names.indices.contains($0) ? names[$0] : nil }.joined(separator: ", ")
    }

    static func timeString(hour: Int, minute: Int) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "h:mm a"
        var comps = DateComponents(); comps.hour = hour; comps.minute = minute
        guard let d = Calendar.current.date(from: comps) else { return "\(hour):\(minute)" }
        return fmt.string(from: d)
    }
}

extension String {
    var capitalizingFirstLetter: String {
        guard let first = first else { return self }
        return first.uppercased() + dropFirst()
    }
}
