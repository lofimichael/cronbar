import SwiftUI

/// Menu-bar presence — Cron's "next event + join without opening the app",
/// translated: next firing countdown, next five, Run Now, NL quick-add.
struct MenuBarView: View {
    @EnvironmentObject var store: CronStore
    @State private var quickText = ""
    @State private var quickParsed: NaturalLanguage.Parsed?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            quickAdd
            Divider()
            upcomingList
            Divider()
            footer
        }
        .frame(width: 340)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "clock.badge.checkmark").font(.system(size: 16))
            VStack(alignment: .leading, spacing: 0) {
                Text("CronBar").font(.system(size: 13, weight: .semibold))
                if let next = store.nextRunJob, let date = next.nextRun {
                    Text("\(next.name) \(RelativeDateTimeFormatter().localizedString(for: date, relativeTo: Date()))")
                        .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                } else {
                    Text("No upcoming runs").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if store.crontabService.mode == .localFile {
                Text("LOCAL").font(.system(size: 8, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Color.orange.opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .padding(10)
    }

    private var quickAdd: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").foregroundStyle(.purple)
                TextField("Quick add: “weekdays 9am backup”", text: $quickText, onCommit: commit)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: quickText) { new in
                        quickParsed = new.isEmpty ? nil : NaturalLanguage.parse(new)
                    }
                Button("Add") { commit() }.disabled(quickParsed == nil)
            }
            if let p = quickParsed {
                Text("\(p.schedule.expression) · \(p.schedule.humanDescription)")
                    .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
            }
        }
        .padding(10)
    }

    func commit() {
        guard let p = quickParsed ?? NaturalLanguage.parse(quickText) else { return }
        store.addJob(CronJob(name: p.name, schedule: p.schedule, command: p.command))
        quickText = ""; quickParsed = nil
    }

    private var upcomingList: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(store.upcoming.prefix(6), id: \.date) { item in
                HStack(spacing: 8) {
                    Circle().fill(jobColor(for: item.job)).frame(width: 7, height: 7)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(item.job.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Text(item.job.command).font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(item.date.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 11, design: .monospaced))
                        Text(RelativeDateTimeFormatter().localizedString(for: item.date, relativeTo: Date()))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Button { store.runNow(jobID: item.job.id) } label: {
                        Image(systemName: "play.circle.fill")
                    }.buttonStyle(.plain).help("Run \(item.job.name) now")
                }
                .padding(.horizontal, 10).padding(.vertical, 4)
            }
            if store.upcoming.isEmpty {
                Text("No upcoming firings.").font(.caption).foregroundStyle(.secondary).padding(10)
            }
        }
        .padding(.vertical, 4)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button("Open CronBar") { openMainWindow() }
            Button("Calendar") { store.view = .calendar; openMainWindow() }
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .padding(10)
        .controlSize(.small)
    }

    func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        for window in NSApp.windows where window.canBecomeMain {
            window.makeKeyAndOrderFront(nil)
            return
        }
    }
}
