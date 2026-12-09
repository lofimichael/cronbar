import SwiftUI
import UniformTypeIdentifiers

// MARK: - History

struct HistoryView: View {
    @EnvironmentObject var store: CronStore
    @State private var selected: HistoryEntry?
    @State private var importing = false
    @State private var daysBack = 30
    @State private var showPredicted = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Picker("Window", selection: $daysBack) {
                    Text("7 days").tag(7); Text("30 days").tag(30); Text("90 days").tag(90)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 220)
                Toggle("Show scheduled (predicted)", isOn: $showPredicted)
                    .toggleStyle(.switch).controlSize(.mini)
                Text("Real runs: Ran OK / Failed / System log. Scheduled = predicted from the timetable, not yet run.")
                    .font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    importing = true
                    Task {
                        _ = await store.historyStore.importFromSystemLog()
                        importing = false
                    }
                } label: {
                    Label(importing ? "Importing…" : "Import from system log", systemImage: "arrow.down.doc")
                }
                .disabled(importing)
                Spacer()
                Text("\(visibleEntries.count) entries")
                    .font(.caption).foregroundStyle(.secondary)
                Menu("Tidy-up") {
                    Button("Clear journal", role: .destructive) { store.historyStore.clear() }
                }
            }
            .padding(10)
            .background(Color(nsColor: .controlBackgroundColor))

            HSplitView {
                List(visibleEntries, selection: $selected) { entry in
                    HStack(spacing: 8) {
                        statusIcon(entry)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.jobName).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            Text(entry.command).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(entry.startedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.system(size: 10, design: .monospaced))
                            Text(statusLabel(entry)).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                        }
                    }
                    .tag(entry)
                }
                .frame(minWidth: 380, maxHeight: .infinity)
                .listStyle(.plain)
                .onAppear { onAppearSelectFirst() }

                detail
                    .frame(minWidth: 300, idealWidth: 360, maxHeight: .infinity)
            }
        }
    }

    func onAppearSelectFirst() {
        if selected == nil { selected = visibleEntries.first }
    }

    func statusLabel(_ e: HistoryEntry) -> String {
        switch e.source {
        case .runNow:
            if e.succeeded == true { return "Ran OK" }
            if e.succeeded == false { return "Failed exit \(e.exitCode ?? -1)" }
            return "Running…"
        case .systemLog: return "System log"
        case .scheduled: return "Scheduled · predicted"
        }
    }

    var visibleEntries: [HistoryEntry] {
        let cutoff = Date().addingTimeInterval(-Double(daysBack) * 86400)
        let journal = store.historyStore.entries.filter { $0.startedAt >= cutoff }
        if !showPredicted {
            return journal.sorted { $0.startedAt > $1.startedAt }
        }
        // Computed scheduled occurrences enrich thin journals (labeled as such).
        var computed: [HistoryEntry] = []
        for job in store.jobs where job.isEnabled {
            let range = cutoff...Date()
            for d in job.schedule.occurrences(in: range).suffix(20) {
                // Skip if a journal entry already covers ~same minute+command.
                let covered = journal.contains { abs($0.startedAt.timeIntervalSince(d)) < 90 && $0.command == job.command }
                if !covered {
                    computed.append(HistoryEntry(id: UUID(), jobID: job.id, jobName: job.name, command: job.command,
                                                 startedAt: d, finishedAt: d, exitCode: nil,
                                                 output: "Scheduled occurrence (computed from the cron expression — no journal record). Run a job from CronBar, or import the system log, for recorded output.",
                                                 source: .scheduled))
                }
            }
        }
        return (journal + computed).sorted { $0.startedAt > $1.startedAt }
    }

    @ViewBuilder
    func statusIcon(_ e: HistoryEntry) -> some View {
        switch e.source {
        case .runNow:
            Image(systemName: e.succeeded == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(e.succeeded == true ? Color.green : Color.red)
        case .systemLog:
            Image(systemName: "doc.text.magnifyingglass").foregroundStyle(.secondary)
        case .scheduled:
            Image(systemName: "clock").foregroundStyle(Color.secondary.opacity(0.6))
        }
    }

    @ViewBuilder
    var detail: some View {
        if let e = selected {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(e.jobName).font(.headline)
                    labeled("Started") { Text(e.startedAt.formatted(date: .complete, time: .standard)).font(.system(size: 11, design: .monospaced)) }
                    if let f = e.finishedAt {
                        labeled("Finished") { Text(f.formatted(date: .omitted, time: .standard)).font(.system(size: 11, design: .monospaced)) }
                    }
                    if let code = e.exitCode {
                        labeled("Exit code") {
                            Text("\(code) \(code == 0 ? "— success" : "— FAILURE")")
                                .bold(code != 0).foregroundStyle(code == 0 ? Color.primary : Color.red)
                                .font(.system(size: 12, design: .monospaced))
                        }
                    }
                    if let dur = e.duration {
                        labeled("Duration") { Text(String(format: "%.2fs", dur)).font(.system(size: 11, design: .monospaced)) }
                    }
                    labeled("Command") {
                        Text(e.command).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                    }
                    labeled("Output") {
                        Text(e.output ?? "(no output captured)").font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                    }
                    Text("Source: \(e.source.rawValue)").font(.caption2).foregroundStyle(.secondary)
                }
                .padding(14)
            }
            .background(Color(nsColor: .controlBackgroundColor))
        } else {
            VStack(spacing: 8) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 24)).foregroundStyle(.secondary)
                Text("Select an entry").foregroundStyle(.secondary)
                Text("Journal = runs launched from CronBar. System-log imports and computed occurrences are labeled.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .controlBackgroundColor))
        }
    }

    func labeled(_ t: String, @ViewBuilder _ c: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(t.uppercased()).font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
            c()
        }
    }
}

// MARK: - Health

struct HealthView: View {
    @EnvironmentObject var store: CronStore
    @State private var confirmingReset = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                let errors = store.healthIssues.filter { $0.severity == .error }.count
                let warnings = store.healthIssues.filter { $0.severity == .warning }.count
                Label("\(errors + warnings) job(s) need attention",
                      systemImage: errors > 0 ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                    .foregroundStyle(errors > 0 ? .red : .secondary)
                    .font(.callout.weight(.medium))
                Spacer()
                Button("Re-check") { store.objectWillChange.send() }
            }
            .padding(10).background(Color(nsColor: .controlBackgroundColor))
            .alert("Reset crontab?", isPresented: $confirmingReset) {
                Button("Cancel", role: .cancel) {}
                Button("Back up & clear all", role: .destructive) { store.resetCrontab() }
            } message: { Text("A backup is saved first; restore from Backups anytime.") }

            if store.healthIssues.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.shield.fill").font(.system(size: 36)).foregroundStyle(.green)
                    Text("Your crontab looks healthy.").font(.headline)
                    Text("No duplicates, dead commands, impossible schedules, or output traps found.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(store.healthIssues) { issue in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: severityIcon(issue.severity))
                            .foregroundStyle(severityColor(issue.severity))
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(issue.title).font(.system(size: 13, weight: .semibold))
                            Text(issue.detail).font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        fixButton(issue)
                        // Jump to job(s)
                        if !issue.jobIDs.isEmpty {
                            Button("Show") {
                                if let first = issue.jobIDs.first { store.selection = [first] }
                                store.view = .jobs
                            }.controlSize(.small)
                        }
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.plain)
            }
        }
    }

    func severityIcon(_ s: HealthIssue.Severity) -> String {
        switch s { case .error: return "xmark.octagon.fill"; case .warning: return "exclamationmark.triangle.fill"; case .info: return "info.circle.fill" }
    }
    func severityColor(_ s: HealthIssue.Severity) -> Color {
        switch s { case .error: return .red; case .warning: return .orange; case .info: return .blue }
    }

    @ViewBuilder
    func fixButton(_ issue: HealthIssue) -> some View {
        switch issue.fix {
        case .disableJob(let id):
            Button("Disable") { store.setEnabled([id], false) }.controlSize(.small)
        case .disableJobs(let ids):
            Button("Disable all") { store.setEnabled(Set(ids), false) }.controlSize(.small)
        case .deleteJobs(let ids):
            Button("Delete") { store.deleteJobs(ids: Set(ids)) }.controlSize(.small)
        default: EmptyView()
        }
    }
}

// MARK: - Workshop (prebuilt library)

struct TemplatesView: View {
    @EnvironmentObject var store: CronStore
    @State private var draftJob: CronJob?
    @State private var showingDraft = false
    @State private var detailTemplate: CronTemplate?
    @State private var searchText = ""
    @State private var category: String = "All"

    private var featured: CronTemplate {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return CronTemplate.library[(day * 7) % CronTemplate.library.count]
    }

    private var filtered: [CronTemplate] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return CronTemplate.library.filter { t in
            (category == "All" || t.category == category)
            && (q.isEmpty || t.name.lowercased().contains(q) || t.summary.lowercased().contains(q)
                || t.category.lowercased().contains(q) || t.script.lowercased().contains(q))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            categoryRail
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if category == "All" && searchText.isEmpty { featuredCard }
                    grid
                }
                .padding(16)
            }
        }
        .sheet(item: $detailTemplate) { t in
            TemplateDetailView(template: t,
                               onAdd: { detailTemplate = nil; draftJob = t.makeJob(); showingDraft = true })
        }
        .sheet(isPresented: $showingDraft) {
            JobEditorView(job: draftJob) { saved in
                if store.jobs.contains(where: { $0.id == saved.id }) { store.updateJob(saved) }
                else { store.addJob(saved); store.view = .jobs }
            }
            .environmentObject(store)
            .frame(width: 760, height: 560)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text("The Workshop").font(.system(size: 22, weight: .bold))
                Text("\(CronTemplate.library.count) prebuilt jobs — inspect the code, then make it yours.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search the Workshop…", text: $searchText)
                    .textFieldStyle(.roundedBorder).frame(width: 220)
            }
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8)
    }

    private var categoryRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", count: CronTemplate.library.count)
                ForEach(CronTemplate.categories, id: \.self) { c in
                    chip(c, count: CronTemplate.library.filter { $0.category == c }.count)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    func chip(_ title: String, count: Int) -> some View {
        let selected = category == title
        return Button { category = title } label: {
            Text("\(title) · \(count)")
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(selected ? Color.accentColor : Color(nsColor: .windowBackgroundColor),
                            in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private var featuredCard: some View {
        let t = featured
        return HStack(alignment: .top, spacing: 16) {
            Image(systemName: t.symbol)
                .font(.system(size: 34))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(categoryColor(t.category), in: RoundedRectangle(cornerRadius: 18))
            VStack(alignment: .leading, spacing: 5) {
                Text("FEATURED FAB").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(.secondary)
                Text(t.name).font(.system(size: 20, weight: .bold)).lineLimit(1)
                Text(t.summary).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                HStack(spacing: 8) {
                    Text(t.humanSchedule).font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.14), in: Capsule())
                    Text(t.expression).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                    if t.destructive { destructivePill }
                }
                HStack(spacing: 8) {
                    Button("Inspect the code") { detailTemplate = t }.buttonStyle(.bordered).controlSize(.small)
                    Button("Add job…") { draftJob = t.makeJob(); showingDraft = true }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.primary.opacity(0.10)))
    }

    private var destructivePill: some View {
        Text("Deletes files")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.orange)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Color.orange.opacity(0.18), in: Capsule())
    }

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12)], spacing: 12) {
            ForEach(filtered) { t in
                Button { detailTemplate = t } label: { card(t) }
                    .buttonStyle(.plain)
            }
        }
    }

    func card(_ t: CronTemplate) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: t.symbol)
                    .font(.system(size: 17))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(categoryColor(t.category), in: RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.name).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(t.category).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if t.destructive { destructivePill }
            }
            Text(t.summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 2)
            Text(t.humanSchedule).font(.system(size: 11, weight: .medium)).lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
    }

    func categoryColor(_ category: String) -> Color {
        let palette: [Color] = [.indigo, .teal, .orange, .pink, .green, .blue, .purple, .mint]
        var h = 0
        for sc in category.unicodeScalars { h = h &* 31 &+ Int(sc.value) }
        return palette[abs(h) % palette.count]
    }
}

struct TemplateDetailView: View {
    var template: CronTemplate
    var onAdd: () -> Void
    @Environment(\.dismiss) var dismiss
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        Image(systemName: template.symbol)
                            .font(.system(size: 26))
                            .foregroundStyle(.white)
                            .frame(width: 58, height: 58)
                            .background(categoryColor(template.category), in: RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(template.name).font(.system(size: 20, weight: .bold))
                            Text(template.category).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Text(template.summary).font(.callout).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                    }
                    if template.destructive {
                        Label("Heads up: this job deletes files. Read the code below before you install it.",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).foregroundStyle(.orange)
                            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                    }
                    labeled("When it runs") {
                        Text(template.humanSchedule).font(.system(size: 14, weight: .medium))
                        if let next = template.schedule?.nextRun(after: Date()) {
                            Text("First run: \(next.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Text(template.expression).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    labeled("The code — inspect it before you install") {
                        codeBlock(template.script.isEmpty ? template.commandPlaceholder : template.script)
                        Button(copied ? "Copied" : "Copy script") { copyScript() }
                            .controlSize(.small)
                    }
                    labeled("Installed as this command (edit paths in the editor)") {
                        codeBlock(template.commandPlaceholder)
                    }
                }
                .padding(20)
            }
            .background(Color(nsColor: .controlBackgroundColor))
            HStack {
                Text("100% inspectable: what you read is exactly what cron runs.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add job…") { onAdd() }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
            .padding(14)
            .background(Color(nsColor: .controlBackgroundColor))
            .overlay(alignment: .top) { Divider() }
        }
        .frame(width: 560, height: 540)
    }

    func codeBlock(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.12)))
    }

    func labeled(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13, weight: .semibold))
            content()
        }
    }

    func copyScript() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(template.script.isEmpty ? template.commandPlaceholder : template.script, forType: .string)
        copied = true
    }

    func categoryColor(_ category: String) -> Color {
        let palette: [Color] = [.indigo, .teal, .orange, .pink, .green, .blue, .purple, .mint]
        var h = 0
        for sc in category.unicodeScalars { h = h &* 31 &+ Int(sc.value) }
        return palette[abs(h) % palette.count]
    }
}

// MARK: - LaunchAgents

struct LaunchAgentsView: View {
    @EnvironmentObject var store: CronStore
    @State private var agents: [LaunchAgentInfo] = []
    @State private var selected: LaunchAgentInfo?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("LaunchAgents").font(.headline)
                Text("~/Library/LaunchAgents — macOS's other scheduler. Convert any calendar agent to a cron job, or export a cron job as an agent. The Calendar view overlays these ghosted.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Refresh") { agents = LaunchAgentService.listUserAgents() }
            }
            .padding(10).background(Color(nsColor: .controlBackgroundColor))

            HSplitView {
                List(agents, selection: $selected) { agent in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Circle().fill(agent.isLoaded ? Color.green : Color.secondary.opacity(0.5)).frame(width: 7, height: 7)
                            Text(agent.label).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            Text(agent.isLoaded ? "Loaded" : "Not loaded")
                                .font(.system(size: 9, weight: .semibold))
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background((agent.isLoaded ? Color.green : Color.secondary).opacity(0.18), in: Capsule())
                        }
                        Text(agent.program).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
                        if !agent.calendarDescriptions.isEmpty {
                            Text(agent.calendarDescriptions.joined(separator: " · "))
                                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        if let iv = agent.startInterval {
                            Text("Every \(iv)s").font(.caption2).foregroundStyle(.secondary)
                        }
                        if agent.runAtLoad { Text("RunAtLoad").font(.caption2).foregroundStyle(.secondary) }
                    }
                    .tag(agent)
                    .padding(.vertical, 2)
                }
                .frame(minWidth: 320, maxHeight: .infinity)
                .listStyle(.plain)

                detail
                    .frame(minWidth: 300, idealWidth: 380)
            }
        }
        .onAppear { agents = LaunchAgentService.listUserAgents() }
    }

    @ViewBuilder
    var detail: some View {
        if let a = selected {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(a.label).font(.headline).textSelection(.enabled)
                    row("Path", a.path)
                    row("Program", (a.arguments.isEmpty ? a.program : a.arguments.joined(separator: " ")))
                    row("Loaded", a.isLoaded ? "yes (launchctl)" : "unknown / not loaded")
                    if !a.calendarCronEquivalents.isEmpty {
                        Text("CRON EQUIVALENTS").font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
                        ForEach(Array(a.calendarCronEquivalents.enumerated()), id: \.offset) { _, expr in
                            HStack {
                                Text(expr).font(.system(size: 12, design: .monospaced))
                                Spacer()
                                Button("Add as cron job") {
                                    guard let s = CronSchedule.parse(expr) else { return }
                                    let cmd = a.arguments.isEmpty ? a.program : a.arguments.joined(separator: " ")
                                    store.addJob(CronJob(name: a.label, schedule: s, command: cmd))
                                }.controlSize(.small)
                            }
                        }
                        Text("Note: launchd intervals are best-effort at wake; cron is wall-clock. Behavior differs around sleep.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    if let iv = a.startInterval {
                        row("StartInterval", "every \(iv) seconds (no direct cron equivalent)")
                    }
                    row("RunAtLoad", a.runAtLoad ? "true" : "false")
                }
                .padding(14)
            }
            .background(Color(nsColor: .controlBackgroundColor))
        } else {
            VStack(spacing: 8) {
                Image(systemName: "gearshape.2").font(.system(size: 24)).foregroundStyle(.secondary)
                Text("Select an agent").foregroundStyle(.secondary)
                Text("\(agents.count) agents in ~/Library/LaunchAgents").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .controlBackgroundColor))
        }
    }

    func row(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(k.uppercased()).font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
            Text(v).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
        }
    }
}

// MARK: - Backups

struct BackupsView: View {
    @EnvironmentObject var store: CronStore
    @State private var backups: [CrontabService.Backup] = []
    @State private var preview: String?
    @State private var previewBackup: CrontabService.Backup?
    @State private var confirmReset = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Backups").font(.headline)
                Text("Copies of your jobs, saved before every change so you can undo a mistake.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Back up now") { backupNow() }
                Button("Refresh") { backups = store.crontabService.listBackups() }
            }
            .padding(10).background(Color(nsColor: .controlBackgroundColor))
            .alert("Reset crontab?", isPresented: $confirmReset) {
                Button("Cancel", role: .cancel) {}
                Button("Back up & clear all", role: .destructive) { store.resetCrontab(); backups = store.crontabService.listBackups() }
            } message: { Text("A backup is saved first.") }

            HSplitView {
                if backups.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "externaldrive.badge.timemachine").font(.system(size: 32)).foregroundStyle(.secondary)
                        Text("No backups yet").font(.headline)
                        Text("CronBar saves a timestamped copy before it changes your scheduled jobs. Your first backup is created on your next change — or create one right now:")
                            .font(.callout).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Back up now") { backupNow() }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(24)
                } else {
                List(backups) { b in
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text").foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(b.date.formatted(date: .abbreviated, time: .standard))
                                .font(.system(size: 12, weight: .medium))
                            Text("\(b.url.lastPathComponent) · \(b.size) bytes")
                                .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Button("Preview") { previewBackup = b; preview = store.crontabService.backupText(b) }
                            .controlSize(.small)
                        Button("Restore") { store.restoreBackup(b); backups = store.crontabService.listBackups() }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                    }
                    .padding(.vertical, 3)
                }
                .frame(minWidth: 360, maxHeight: .infinity)
                .listStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(previewBackup.map { "Preview — \($0.date.formatted())" } ?? "Preview")
                        .font(.headline)
                    if let preview {
                        Text(preview).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text("Select Preview on a backup to inspect it before restoring.")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(14)
                .frame(minWidth: 300, idealWidth: 380)
                .background(Color(nsColor: .controlBackgroundColor))
            }
        }
        .onAppear { backups = store.crontabService.listBackups() }
    }

    func backupNow() {
        // Force a backup of the current system file by saving the same document.
        _ = store.crontabService.save(store.document)
        backups = store.crontabService.listBackups()
        store.showToast("Backup written (\(backups.count) total).", undoable: false)
    }
}
