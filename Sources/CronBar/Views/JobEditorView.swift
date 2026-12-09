import SwiftUI

/// Full job editor. Schedule builder (visual + advanced) with a LIVE preview
/// pane — next five runs, human description, DST warnings — updating on every
/// keystroke, Cron-inspector style. Commit with ⌘⏎ / Save.
struct JobEditorView: View {
    var existingJob: CronJob?
    var onSave: (CronJob) -> Void
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: CronStore

    @State private var name: String
    @State private var command: String
    @State private var tagsText: String
    @State private var notesText: String
    @State private var enabled: Bool
    @State private var builderKind: BuilderKind = .daily
    @State private var everyMinutes: Int = 15
    @State private var hour: Int = 9
    @State private var minute: Int = 0
    @State private var weekdays: Set<Int> = [1,2,3,4,5]
    @State private var domValue: Int = 1
    @State private var monthValue: Int = 1
    @State private var dowValue: Int = 0
    @State private var advancedText: String = "0 9 * * *"
    @State private var isReboot = false

    enum BuilderKind: String, CaseIterable { case every = "Every", daily = "Daily", weekly = "Weekly", monthly = "Monthly", yearly = "Yearly", atStartup = "At startup", advanced = "Expression" }

    init(job: CronJob?, onSave: @escaping (CronJob) -> Void) {
        self.existingJob = job
        self.onSave = onSave
        _name = State(initialValue: job?.name ?? "")
        _command = State(initialValue: job?.command ?? "")
        _tagsText = State(initialValue: job?.tags.joined(separator: ", ") ?? "")
        _notesText = State(initialValue: (job?.commentLines ?? []).map { String($0.dropFirst()).trimmingCharacters(in: .whitespaces) }.joined(separator: "\n"))
        _enabled = State(initialValue: job?.isEnabled ?? false)
        if let job {
            _isReboot = State(initialValue: job.schedule.isReboot)
            _advancedText = State(initialValue: job.schedule.expression)
            if let h = job.schedule.hour.singleValue { _hour = State(initialValue: h) }
            if let m = job.schedule.minute.singleValue { _minute = State(initialValue: m) }
            _weekdays = State(initialValue: job.schedule.dayOfWeek.values.isEmpty ? [1,2,3,4,5] : job.schedule.dayOfWeek.values)
            if let d = job.schedule.dayOfMonth.singleValue { _domValue = State(initialValue: d) }
            if let mo = job.schedule.month.singleValue { _monthValue = State(initialValue: mo) }
            if let dw = job.schedule.dayOfWeek.singleValue { _dowValue = State(initialValue: dw) }
            // Infer builder kind.
            if job.schedule.isReboot { _builderKind = State(initialValue: .atStartup) }
            else if job.schedule.minute.values.count > 1 || job.schedule.hour.isAll { _builderKind = State(initialValue: .every) }
            else if !job.schedule.dayOfWeek.isAll && job.schedule.dayOfMonth.isAll && job.schedule.month.isAll { _builderKind = State(initialValue: .weekly) }
            else if !job.schedule.dayOfMonth.isAll || !job.schedule.month.isAll { _builderKind = State(initialValue: job.schedule.month.isAll ? .monthly : .yearly) }
            else { _builderKind = State(initialValue: .daily) }
        }
    }

    var builtSchedule: CronSchedule? {
        switch builderKind {
        case .atStartup: return .reboot()
        case .every:
            guard everyMinutes >= 1 else { return nil }
            return CronSchedule(minute: CronField(values: Set(stride(from: 0, through: 59, by: everyMinutes)), minValue: 0, maxValue: 59, originalSpec: "*/\(everyMinutes)"),
                                hour: .all(min: 0, max: 23), dayOfMonth: .all(min: 1, max: 31), month: .all(min: 1, max: 12), dayOfWeek: .all(min: 0, max: 6))
        case .daily:
            return CronSchedule.parse("\(minute) \(hour) * * *")
        case .weekly:
            let dow = weekdays.isEmpty ? [Calendar.current.component(.weekday, from: Date()) - 1] : Array(weekdays).sorted()
            let spec = dow.map(String.init).joined(separator: ",")
            return CronSchedule.parse("\(minute) \(hour) * * \(spec)")
        case .monthly:
            return CronSchedule.parse("\(minute) \(hour) \(domValue) * *")
        case .yearly:
            return CronSchedule.parse("\(minute) \(hour) \(domValue) \(monthValue) *")
        case .advanced:
            return CronSchedule.parse(advancedText)
        }
    }

    var advancedValid: Bool { CronSchedule.parse(advancedText) != nil }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(existingJob == nil ? "New scheduled job" : "Edit scheduled job").font(.system(size: 17, weight: .semibold))
                Spacer()
                Toggle(existingJob == nil ? "Turn on after adding" : "On", isOn: $enabled).toggleStyle(.switch).controlSize(.small)
            }
            .padding(14)
            .background(Color(nsColor: .controlBackgroundColor))

            HSplitView {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        field("What should we call it?") {
                            TextField("e.g. Daily backup", text: $name).textFieldStyle(.roundedBorder)
                        }
                        field("What should run?") {
                            TextField("Choose an app, folder or script…", text: $command)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12, design: .monospaced))
                            Button("Choose from your Mac…") { pickCommandFile() }
                                .controlSize(.small)
                            Text("Type a command, or pick a file. It runs in a shell, so pipes and >> log redirects work.")
                                .font(.caption2).foregroundStyle(.secondary)
                        }

                        field("Schedule") {
                            Picker("", selection: $builderKind) {
                                ForEach(BuilderKind.allCases.filter { [.every, .daily, .weekly, .monthly, .advanced].contains($0) || $0 == builderKind }, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            builderFields
                        }

                    }
                    .padding(16)
                }
                .frame(minWidth: 420)

                previewPane
                    .frame(minWidth: 240, idealWidth: 270, maxWidth: 320)
            }

            HStack {
                if existingJob != nil { Text("⌘⏎ saves · Esc cancels").font(.caption2).foregroundStyle(.secondary) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(existingJob == nil ? "Add job" : "Save changes") { save() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
            .padding(12)
            .background(Color(nsColor: .controlBackgroundColor))
        }
        .onChange(of: builderKind) { kind in
            if kind != .advanced, let s = builtSchedule { advancedText = s.expression }
        }
    }

    var canSave: Bool {
        builtSchedule != nil && !command.trimmingCharacters(in: .whitespaces).isEmpty
            && (builderKind != .advanced || advancedValid)
    }

    func field(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.primary)
            content()
        }
    }

    @ViewBuilder
    var builderFields: some View {
        switch builderKind {
        case .every:
            HStack {
                Text("Every").font(.callout)
                Stepper("\(everyMinutes) minute\(everyMinutes == 1 ? "" : "s")", value: $everyMinutes, in: 1...59, step: 1)
                Spacer()
            }
        case .daily, .weekly, .monthly, .yearly:
            VStack(alignment: .leading, spacing: 8) {
                timePickerRow
                if builderKind == .weekly { weekdayPicker }
                if builderKind == .monthly {
                    HStack { Text("On day").font(.callout)
                        Stepper("\(domValue)", value: $domValue, in: 1...31)
                        Spacer() }
                }
                if builderKind == .yearly {
                    HStack {
                        Text("On").font(.callout)
                        Picker("", selection: $monthValue) {
                            ForEach(1...12, id: \.self) { Text(CronSchedule.monthNames[$0 - 1].capitalized).tag($0) }
                        }.frame(width: 130)
                        Text("day").font(.callout)
                        Stepper("\(domValue)", value: $domValue, in: 1...31)
                        Spacer()
                    }
                }
            }
        case .atStartup:
            Label("Runs once at login/boot via @reboot. No calendar time.", systemImage: "power")
                .font(.callout).foregroundStyle(.secondary)
        case .advanced:
            VStack(alignment: .leading, spacing: 4) {
                TextField("0 9 * * 1-5", text: $advancedText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13, design: .monospaced))
                Text("min hour dom month dow — supports *, lists, ranges, steps, names (jan, mon), @daily/@hourly/@reboot…")
                    .font(.caption2).foregroundStyle(.secondary)
                if !advancedValid && !advancedText.isEmpty {
                    Label("Invalid expression — check field count and ranges.", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.red)
                }
                HStack(spacing: 6) {
                    ForEach(["@hourly","@daily","@weekly","@monthly","@reboot","*/15 * * * *","0 9 * * 1-5"], id: \.self) { preset in
                        Button(preset) { advancedText = preset }
                            .font(.system(size: 10, design: .monospaced)).controlSize(.small)
                    }
                }
            }
        }
    }

    var timePickerRow: some View {
        HStack(spacing: 8) {
            Text("At").font(.callout)
            Picker("", selection: $hour) {
                ForEach(0...23, id: \.self) { Text(CronSchedule.timeString(hour: $0, minute: 0)).tag($0) }
            }.frame(width: 110)
            Text(":").font(.callout)
            Picker("", selection: $minute) {
                ForEach(0...59, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
            }.frame(width: 80)
            Spacer()
        }
    }

    var weekdayPicker: some View {
        let labels = ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]
        return HStack(spacing: 4) {
            ForEach(0...6, id: \.self) { d in
                Button(labels[d]) {
                    if weekdays.contains(d) { weekdays.remove(d) } else { weekdays.insert(d) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(weekdays.contains(d) ? .accentColor : .secondary)
                .background(weekdays.contains(d) ? Color.accentColor.opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            }
            Spacer()
            Button("Weekdays") { weekdays = [1,2,3,4,5] }.controlSize(.mini)
            Button("Daily") { weekdays = [0,1,2,3,4,5,6] }.controlSize(.mini)
        }
    }

    // MARK: Live preview pane

    var previewPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("LIVE PREVIEW").font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
                if let s = builtSchedule {
                    Text(s.humanDescription)
                        .font(.system(size: 16, weight: .semibold))
                        .textSelection(.enabled)
                    DisclosureGroup("Details") {
                        Text(s.expression)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    .font(.caption)
                    Divider()
                    if s.isReboot {
                        Text("Fires at startup only.").font(.caption).foregroundStyle(.secondary)
                    } else {
                        let nexts = s.nextRuns(after: Date(), count: 5)
                        if nexts.isEmpty {
                            Label("No occurrence in the next 5 years — this schedule never fires (check dates like Feb 31).", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption).foregroundStyle(.red)
                        } else {
                            ForEach(Array(nexts.enumerated()), id: \.offset) { idx, date in
                                HStack {
                                    Text("\(idx + 1).").font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                                    Text(date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.system(size: 11, design: .monospaced))
                                    Spacer()
                                    if crossesDST(to: date) {
                                        Text("DST").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(.orange)
                                    }
                                }
                            }
                            Text("Uses your Mac time zone. If the clocks go forward in spring, this still runs at your chosen time.")
                                .font(.caption2).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    // Command existence hint.
                    if let token = firstExecutable(command), !token.isEmpty {
                        let exists = commandExistsHint(token)
                        if !exists {
                            Label("`\(token)` not found in PATH dirs — cron uses a minimal PATH (/usr/bin:/bin). Use an absolute path or set PATH= in the crontab.", systemImage: "exclamationmark.triangle")
                                .font(.caption).foregroundStyle(.orange)
                        }
                    }
                } else {
                    Text("Invalid schedule.").foregroundStyle(.red).font(.caption)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    func crossesDST(to date: Date) -> Bool {
        guard let t = TimeZone.current.nextDaylightSavingTimeTransition(after: Date()) else { return false }
        return t <= date
    }

    func firstExecutable(_ cmd: String) -> String? {
        let tmp = CronJob(name: "x", schedule: CronSchedule.parse("@daily")!, command: cmd)
        return tmp.executableToken
    }

    func commandExistsHint(_ token: String) -> Bool {
        if token.contains("/") {
            let expanded = token
                .replacingOccurrences(of: "${HOME}", with: NSHomeDirectory())
                .replacingOccurrences(of: "$HOME", with: NSHomeDirectory())
            return FileManager.default.fileExists(atPath: (expanded as NSString).expandingTildeInPath)
        }
        let builtins: Set<String> = ["cd","echo","test","[","printf","export","true","false","sleep"]
        if builtins.contains(token) { return true }
        for dir in ["/opt/homebrew/bin","/usr/local/bin","/usr/bin","/bin"] where FileManager.default.isExecutableFile(atPath: "\(dir)/\(token)") { return true }
        return false
    }

    func pickCommandFile() {
        let panel = NSOpenPanel()
        panel.title = "Choose what should run"
        panel.prompt = "Choose"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            command = url.path
        }
    }

    func save() {
        guard let schedule = builtSchedule else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        var job: CronJob
        if var existing = existingJob {
            existing.name = trimmedName.isEmpty ? CronJob.derivedName(from: command) : trimmedName
            existing.command = command.trimmingCharacters(in: .whitespaces)
            existing.schedule = schedule
            existing.isEnabled = enabled
            existing.tags = tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            existing.commentLines = notesText.isEmpty ? [] : notesText.components(separatedBy: "\n").map { "# \($0)" }
            existing.originalExpression = nil
            job = existing
        } else {
            job = CronJob(name: trimmedName.isEmpty ? CronJob.derivedName(from: command) : trimmedName,
                          schedule: schedule,
                          command: command.trimmingCharacters(in: .whitespaces),
                          isEnabled: enabled,
                          commentLines: notesText.isEmpty ? [] : notesText.components(separatedBy: "\n").map { "# \($0)" },
                          tags: tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
                          originalExpression: nil)
        }
        onSave(job)
        dismiss()
    }
}

// MARK: - Raw crontab editor

struct RawCrontabEditorView: View {
    @EnvironmentObject var store: CronStore
    @Environment(\.dismiss) var dismiss
    @State private var text: String = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Raw crontab").font(.headline)
                Text("Full file — env vars, comments, everything. Parsed on save; unrecognized lines are preserved.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Restore embedded demo") { text = CrontabService.demoCrontabText() }.controlSize(.small)
            }
            .padding(12).background(Color(nsColor: .controlBackgroundColor))
            TextEditor(text: $text)
                .font(.system(size: 12, design: .monospaced))
                .padding(6)
            HStack {
                let parsed = CrontabDocument.parse(text)
                Text("\(parsed.jobs.count) job(s) · \(parsed.environments.count) env var(s)")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save crontab") {
                    store.apply(CrontabDocument.parse(text), toastMessage: "Raw crontab saved (\(CrontabDocument.parse(text).jobs.count) jobs).")
                    dismiss()
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
            .padding(12).background(Color(nsColor: .controlBackgroundColor))
        }
        .onAppear { text = store.document.renderedText }
    }
}
