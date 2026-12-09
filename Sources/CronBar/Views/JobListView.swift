import SwiftUI

/// Tag color: deterministic from tag/name hash — Cron's surgical accent blocks.
func jobColor(for job: CronJob) -> Color {
    let palette: [Color] = [.purple, .blue, .teal, .green, .orange, .pink, .indigo, .mint]
    let key = job.tags.first ?? job.name
    var hash = 0
    for scalar in key.unicodeScalars { hash = hash &* 31 &+ Int(scalar.value) }
    return palette[abs(hash) % palette.count]
}

struct JobListView: View {
    @EnvironmentObject var store: CronStore
    @State private var editingJob: CronJob?
    @State private var showingEditor = false
    @State private var quickText = ""
    @State private var quickParsed: NaturalLanguage.Parsed?
    @FocusState private var filterFocused: Bool
    @FocusState private var quickFocused: Bool
    @State private var confirmReset = false
    @State private var confirmDelete = false

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                quickAddBar
                filterBar
                jobTable
                toolbarBar
            }
            .frame(minWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
            inspector
                .frame(minWidth: 280, idealWidth: 320, maxWidth: 400, maxHeight: .infinity)
        }
        .sheet(isPresented: $showingEditor) {
            JobEditorView(job: editingJob) { saved in
                if editingJob == nil { store.addJob(saved) } else { store.updateJob(saved) }
            }
            .environmentObject(store)
            .frame(width: 760, height: 560)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CronBarNewJob"))) { _ in
            editingJob = nil; showingEditor = true
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CronBarFocusFilter"))) { _ in
            filterFocused = true
        }
        .onAppear { autoSelectFirstJob() }
        .alert("Reset crontab?", isPresented: $confirmReset) {
            Button("Cancel", role: .cancel) {}
            Button("Back up & clear all", role: .destructive) { store.resetCrontab() }
        } message: {
            Text("Every job will be removed from your crontab. A timestamped backup is saved first and can be restored from Backups.")
        }
        .alert("Delete selected jobs?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { store.deleteJobs(ids: store.selection) }
        } message: {
            Text("\(store.selection.count) job(s) will be removed. Undo (⌘Z) brings them back.")
        }
    }

    // MARK: Quick add (natural language — Cron's signature)

    private var quickAddBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").foregroundStyle(.purple)
                TextField("Add a job in plain words — “backup every day at 2am”", text: $quickText, onCommit: commitQuick)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .focused($quickFocused)
                    .onChange(of: quickText) { new in
                        quickParsed = new.trimmingCharacters(in: .whitespaces).isEmpty ? nil : NaturalLanguage.parse(new)
                    }
                Button("Add") { commitQuick() }
                    .disabled(quickParsed == nil)
                    .buttonStyle(.borderedProminent)
            }
            if let p = quickParsed {
                HStack(spacing: 6) {
                    Text(p.schedule.expression)
                        .font(.system(size: 11, design: .monospaced)).bold()
                    Text("· \(p.schedule.humanDescription)")
                        .font(.caption).foregroundStyle(.secondary)
                    if let next = p.schedule.nextRun(after: Date()) {
                        Text("· next \(next.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("↵ to add").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    /// Prefill the inspector with the next-running job so the pane is never a void.
    func autoSelectFirstJob() {
        guard store.selection.isEmpty, let next = store.nextRunJob else { return }
        store.selection = [next.id]
    }

    func commitQuick() {
        guard let p = quickParsed ?? NaturalLanguage.parse(quickText) else { return }
        let job = CronJob(name: p.name, schedule: p.schedule, command: p.command, originalExpression: nil)
        store.addJob(job, toast: true)
        quickText = ""; quickParsed = nil
    }

    // MARK: Filter

    private var filterBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search your jobs…", text: $store.filterText)
                .textFieldStyle(.plain)
                .focused($filterFocused)
            if !store.filterText.isEmpty {
                Button { store.filterText = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Button("Clean crontab (dedupe + normalize)") { store.cleanCrontab() }
                Button("Back up now", action: backupNow)
                Divider()
                Button("Share schedule summary") { copyShareSummary() }
                Button("Reset — clear entire crontab…", role: .destructive) { confirmReset = true }
            } label: {
                Label("Tidy-up", systemImage: "wrench.and.screwdriver")
            }
            .menuStyle(.borderlessButton)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
    }

    func backupNow() {
        _ = store.crontabService.save(store.document) // save() backs up current system file first
        store.showToast("Backup written to Application Support/CronBar/backups.", undoable: false)
    }

    func copyShareSummary() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(store.shareSummaryText(), forType: .string)
        store.showToast("Schedule summary copied — paste it anywhere (Cron-style share).", undoable: false)
    }

    // MARK: Table

    private var jobTable: some View {
        let jobs = store.filteredJobs
        return VStack(spacing: 0) {
            if jobs.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray").font(.system(size: 28)).foregroundStyle(.secondary)
                    Text(store.jobs.isEmpty ? "No jobs yet — ⌘N or quick-add above." : "No jobs match “\(store.filterText)”.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $store.selection) {
                    ForEach(jobs) { job in
                        JobRowView(job: job)
                            .tag(job.id)
                            .contextMenu { jobContextMenu(job) }
                    }
                }
                .listStyle(.plain)
            }
        }
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    func jobContextMenu(_ job: CronJob) -> some View {
        Button(job.isEnabled ? "Disable" : "Enable") { store.setEnabled([job.id], !job.isEnabled) }
        Button("Run Now (⌘⏎)") { store.runNow(jobID: job.id) }
        Button("Duplicate (⌘D)") { store.duplicateJobs(ids: [job.id]) }
        Divider()
        Button("Edit…") { editingJob = job; showingEditor = true }
        Button("Copy crontab line") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(job.crontabLine, forType: .string)
        }
        Divider()
        Button("Delete", role: .destructive) { store.deleteJobs(ids: [job.id]) }
    }

    private var toolbarBar: some View {
        // One primary action, essentials only — attention stays on the jobs.
        HStack(spacing: 12) {
            Button { editingJob = nil; showingEditor = true } label: {
                Label("New scheduled job", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut("n", modifiers: .command)
            Button("Run now") { if let id = store.selection.first { store.runNow(jobID: id) } }
                .controlSize(.large)
                .disabled(store.selection.count != 1)
            Button("Delete", role: .destructive) { confirmDelete = true }
                .controlSize(.large)
                .disabled(store.selection.isEmpty)
            Spacer()
            Text("\(store.jobs.filter(\.isEnabled).count) scheduled · \(store.jobs.filter(\.isEnabled).count) on")
                .font(.callout).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    var jobToggleTitle: String {
        guard let id = store.selection.first, let j = store.jobs.first(where: { $0.id == id }) else { return "Enable/Disable" }
        return j.isEnabled ? "Disable" : "Enable"
    }

    func toggleSelection() {
        guard let id = store.selection.first, let j = store.jobs.first(where: { $0.id == id }) else { return }
        store.setEnabled([id], !j.isEnabled)
    }

    // MARK: Inspector (Cron's right detail column)

    private var inspector: some View {
        Group {
            if let id = store.selection.first, store.selection.count == 1,
               let job = store.jobs.first(where: { $0.id == id }) {
                JobInspectorView(job: job, onEdit: { editingJob = job; showingEditor = true })
            } else if store.selection.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "cursorarrow.click").font(.system(size: 26)).foregroundStyle(.secondary)
                    Text("Tap a job to see its next runs")
                        .foregroundStyle(.secondary)
                    Text("Next runs across your jobs")
                        .font(.caption).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(store.upcoming.prefix(6), id: \.date) { item in
                            HStack {
                                Circle().fill(jobColor(for: item.job)).frame(width: 7, height: 7)
                                Text(item.job.name).font(.caption).lineLimit(1)
                                Spacer()
                                Text(item.date.formatted(date: .omitted, time: .shortened))
                                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(16)
            } else {
                VStack(spacing: 8) {
                    Text("\(store.selection.count) jobs selected")
                        .font(.headline)
                    Text("Use the toolbar to enable, duplicate, run, or delete in bulk.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(16)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

struct JobRowView: View {
    var job: CronJob
    @EnvironmentObject var store: CronStore

    var body: some View {
        simpleCard
    }

    // Simple aesthetic: airy rounded card, plain-English schedule, big type.
    var simpleCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: job.isEnabled ? "clock.fill" : "moon.zzz.fill")
                .font(.system(size: 15))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Color.primary.opacity(0.78), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(job.name)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .foregroundStyle(job.isEnabled ? .primary : .secondary)
                Text(job.schedule.humanDescription)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    if job.schedule.isReboot {
                        Text("Runs at startup")
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.15), in: Capsule())
                    } else if let next = job.schedule.nextRun(after: Date()) {
                        Text("Next: \(next.formatted(date: .abbreviated, time: .shortened))")
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.16), in: Capsule())
                    } else {
                        Text("Never runs — check the schedule")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(.red)
                    }
                    if !job.tags.isEmpty {
                        Text(job.tags.joined(separator: " · "))
                            .font(.system(size: 10, design: .monospaced)).foregroundStyle(.tertiary)
                    }
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: Binding(
                get: { job.isEnabled },
                set: { store.setEnabled([job.id], $0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.large)
            .labelsHidden()
            .accessibilityLabel(job.isEnabled ? "Pause \(job.name)" : "Resume \(job.name)")
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08), lineWidth: 1))
        .opacity(job.isEnabled ? 1 : 0.75)
        .padding(.vertical, 3)
    }
}

struct JobInspectorView: View {
    var job: CronJob
    var onEdit: () -> Void
    @EnvironmentObject var store: CronStore
    @State private var running = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Circle().fill(job.isEnabled ? jobColor(for: job) : Color.secondary).frame(width: 10, height: 10)
                    Text(job.name).font(.system(size: 16, weight: .semibold)).lineLimit(2)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { job.isEnabled },
                        set: { store.setEnabled([job.id], $0) }
                    )).toggleStyle(.switch).controlSize(.small)
                }

                labeled("When it runs") {
                    Text(job.schedule.humanDescription)
                        .font(.system(size: 14, weight: .medium)).textSelection(.enabled)
                    DisclosureGroup("Details") {
                        Text(job.schedule.expression)
                            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    .font(.caption)
                }

                labeled("What it runs") {
                    Text(job.command)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                    Button("Copy command") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(job.command, forType: .string)
                    }
                    .controlSize(.mini)
                }

                if !job.commentLines.isEmpty {
                    labeled("Notes") {
                        ForEach(job.commentLines.filter { !$0.hasPrefix("# cronbar") }, id: \.self) { line in
                            Text(String(line.dropFirst()).trimmingCharacters(in: .whitespaces))
                                .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    }
                }

                labeled("Next 5 runs") {
                    if job.schedule.isReboot {
                        Text("At every startup (no calendar time).")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(job.schedule.nextRuns(after: Date(), count: 5).enumerated()), id: \.offset) { idx, date in
                            HStack {
                                Text("\(idx + 1).").font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                                Text(date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.system(size: 11, design: .monospaced))
                                Spacer()
                                Text(RelativeDateTimeFormatter().localizedString(for: date, relativeTo: Date()))
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        if let last = job.lastRun {
                            Text("Last scheduled: \(last.formatted(date: .abbreviated, time: .shortened)) (computed)")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }

                if let out = job.outputFile {
                    labeled("Output") {
                        Text(out).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        Button("Tail output file") { tailOutput(out) }
                            .controlSize(.small)
                    }
                }

                let runs = store.historyStore.entries(for: job.id)
                if !runs.isEmpty {
                    labeled("Recent runs") {
                        ForEach(runs.prefix(3)) { entry in
                            HStack(spacing: 6) {
                                Image(systemName: entry.succeeded == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(entry.succeeded == true ? Color.green : Color.red)
                                Text(entry.startedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).lineLimit(1)
                                Spacer()
                                if let dur = entry.duration {
                                    Text("\(String(format: "%.1f", dur))s").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                HStack(spacing: 8) {
                    Button("Edit…") { onEdit() }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                    Button(running ? "Running…" : "Run Now") {
                        running = true
                        store.runNow(jobID: job.id)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { running = false }
                    }
                    .disabled(running)
                    .controlSize(.small)
                    Button("Duplicate") { store.duplicateJobs(ids: [job.id]) }
                        .controlSize(.small)
                }
                Text("⌘⏎ runs the selected job now · ⌘D duplicates")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    func labeled(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
            content()
        }
        .padding(10)
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }

    func tailOutput(_ path: String) {
        let expanded = (path as NSString).expandingTildeInPath
        guard let text = try? String(contentsOfFile: expanded, encoding: .utf8) else {
            store.showToast("No readable output at \(path) yet.", undoable: false); return
        }
        let tail = String(text.suffix(6000))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(tail, forType: .string)
        store.showToast("Last output of \(job.name) copied to clipboard.", undoable: false)
    }
}
