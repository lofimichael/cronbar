import SwiftUI

/// ⌘K Command Palette — Cron's signature "every action, one keystroke" surface.
/// Fuzzy-filtered jobs + actions, shortcut hints right-aligned in mono.
struct CommandPaletteView: View {
    @EnvironmentObject var store: CronStore
    @Environment(\.dismiss) var dismiss
    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var focused: Bool

    struct Item: Identifiable {
        var id: String
        var title: String
        var subtitle: String
        var symbol: String
        var shortcut: String?
        var action: () -> Void
    }

    var items: [Item] { buildItems() }

    func buildItems() -> [Item] {
        var out: [Item] = []
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()

        // Natural-language quick add first (Cron-style sentence creation).
        if !q.isEmpty, let parsed = NaturalLanguage.parse(query) {
            out.append(Item(id: "nl", title: "Add: \(parsed.command)", subtitle: "\(parsed.schedule.expression) · \(parsed.schedule.humanDescription)", symbol: "sparkles", shortcut: "↵") {
                store.addJob(CronJob(name: parsed.name, schedule: parsed.schedule, command: parsed.command))
                dismiss()
            })
        }

        // Jobs.
        for job in store.jobs {
            out.append(Item(id: job.id.uuidString, title: job.name, subtitle: "\(job.schedule.humanDescription) — \(job.command)", symbol: job.isEnabled ? "clock" : "clock.badge.xmark", shortcut: nil) {
                store.selection = [job.id]
                store.view = .jobs
                dismiss()
            })
        }

        // Actions.
        let actions: [(String, String, String, String?, () -> Void)] = [
            ("New job", "Create a scheduled job…", "plus", "⌘N", { NotificationCenter.default.post(name: Notification.Name("CronBarNewJob"), object: nil); dismiss() }),
            ("Run selected job now", "", "play.fill", "⌘⏎", { if let id = store.selection.first { store.runNow(jobID: id) }; dismiss() }),
            ("Toggle selected job", "", "power", nil, { if let id = store.selection.first, let j = store.jobs.first(where: { $0.id == id }) { store.setEnabled([id], !j.isEnabled) }; dismiss() }),
            ("Duplicate selected", "", "doc.on.doc", "⌘D", { store.duplicateJobs(ids: store.selection); dismiss() }),
            ("Undo last change", "", "arrow.uturn.backward", "⌘Z", { store.undo(); dismiss() }),
            ("Go to Scheduled Jobs", "", "list.bullet.rectangle", "⌘1", { store.view = .jobs; dismiss() }),
            ("Go to Calendar", "Week timeline with drag-to-reschedule", "calendar", "⌘2", { store.view = .calendar; dismiss() }),
            ("Go to History", "", "clock.arrow.circlepath", "⌘3", { store.view = .history; dismiss() }),
            ("Go to Needs attention", "\(store.healthIssues.count) issue(s)", "stethoscope", "⌘4", { store.view = .health; dismiss() }),
            ("Go to Workshop", "", "square.stack.3d.up", "⌘5", { store.view = .templates; dismiss() }),
            ("Go to System agents", "", "gearshape.2", nil, { store.view = .launchAgents; dismiss() }),
            ("Go to Backups", "", "externaldrive.badge.timemachine", "⌘7", { store.view = .backups; dismiss() }),
            ("Edit raw crontab", "Full-file editing", "text.magnifyingglass", nil, { NotificationCenter.default.post(name: Notification.Name("CronBarRawEditor"), object: nil); dismiss() }),
            ("Clean crontab", "Remove duplicates, normalize blank lines", "wand.and.stars", nil, { store.cleanCrontab(); dismiss() }),
            ("Copy schedule summary", "Cron-style shareable text", "doc.on.clipboard", nil, { copyShare(); dismiss() }),
            ("Import from system log", "Pull cron CMD lines into History", "arrow.down.doc", nil, { Task { _ = await store.historyStore.importFromSystemLog() }; dismiss() }),
            ("Reload from crontab", "", "arrow.clockwise", nil, { store.reloadFromService(); dismiss() }),
            ("Reset — clear crontab…", "Backs up first", "trash", nil, { store.resetCrontab(); dismiss() }),
        ]
        for (title, sub, sym, sc, act) in actions {
            out.append(Item(id: title, title: title, subtitle: sub, symbol: sym, shortcut: sc, action: act))
        }

        // Templates.
        for t in CronTemplate.builtins {
            out.append(Item(id: "tpl-\(t.id)", title: "Template: \(t.name)", subtitle: "\(t.expression) · \(t.detail)", symbol: t.symbol, shortcut: nil) {
                store.addJob(t.makeJob()); dismiss()
            })
        }

        if q.isEmpty { return out }
        return out.filter { fuzzy($0.title + " " + $0.subtitle, q) }
    }

    func fuzzy(_ haystack: String, _ needle: String) -> Bool {
        let h = haystack.lowercased()
        if h.contains(needle) { return true }
        var idx = h.startIndex
        for ch in needle {
            guard let found = h[idx...].firstIndex(of: ch) else { return false }
            idx = h.index(after: found)
        }
        return true
    }

    func copyShare() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(store.shareSummaryText(), forType: .string)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "command").foregroundStyle(.secondary)
                TextField("Type a command, a job name, or a sentence — “weekdays 9am backup”…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .focused($focused)
                    .onSubmit { runSelected() }
                    .onChange(of: query) { _ in selectedIndex = 0 }
                Text("esc").kbdHint("esc")
            }
            .padding(12)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                            HStack(spacing: 10) {
                                Image(systemName: item.symbol).foregroundStyle(.secondary).frame(width: 18)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title).font(.system(size: 13, weight: idx == selectedIndex ? .semibold : .regular)).lineLimit(1)
                                    if !item.subtitle.isEmpty {
                                        Text(item.subtitle).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                Spacer()
                                if let sc = item.shortcut { Text(sc).kbdHint(sc) }
                            }
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(idx == selectedIndex ? Color.accentColor.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                            .onTapGesture { item.action() }
                            .onHover { hovering in if hovering { selectedIndex = idx } }
                            .id(idx)
                        }
                        if items.isEmpty {
                            Text("No matches for “\(query)”.")
                                .foregroundStyle(.secondary).padding(20)
                        }
                    }
                    .padding(6)
                }
                .onChange(of: selectedIndex) { new in
                    withAnimation { proxy.scrollTo(new, anchor: .center) }
                }
            }
            Divider()
            HStack(spacing: 14) {
                shortcutLegend("↑↓ navigate")
                shortcutLegend("↵ open")
                shortcutLegend("esc close")
                Spacer()
                Text("\(items.count) actions & jobs").font(.caption2).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Color(nsColor: .controlBackgroundColor))
        }
        .onAppear { focused = true }
        .onKeyPress(.upArrow) { selectedIndex = max(0, selectedIndex - 1); return .handled }
        .onKeyPress(.downArrow) { selectedIndex = min(max(items.count - 1, 0), selectedIndex + 1); return .handled }
        .onKeyPress(.escape) { dismiss(); return .handled }
        .onKeyPress(.return) { runSelected(); return .handled }
    }

    func shortcutLegend(_ s: String) -> some View {
        HStack(spacing: 4) {
            Text(s).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
        }
    }

    func runSelected() {
        guard items.indices.contains(selectedIndex) else { return }
        items[selectedIndex].action()
    }
}
