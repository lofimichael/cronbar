import SwiftUI

/// Week timeline: crontab jobs plotted at their fire times, LaunchAgents overlaid
/// (ghosted). Drag a block to a new hour/day to reschedule — Cron-style live
/// editing with an undo toast. Double-click a block to open the full editor.
struct CalendarView: View {
    @EnvironmentObject var store: CronStore
    @State private var weekStart: Date = CalendarView.mondayOfWeek(containing: Date())
    @State private var hoverTarget: String?
    @State private var editingJob: CronJob?
    @State private var showingEditor = false
    @State private var agents: [LaunchAgentInfo] = []
    @State private var showAgents = true

    static func mondayOfWeek(containing date: Date) -> Date {
        let cal = Calendar.current
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return cal.startOfDay(for: cal.date(from: comps) ?? date)
    }

    private var weekDays: [Date] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: weekStart) }
    }
    private var weekRange: ClosedRange<Date> {
        let start = weekStart
        let end = Calendar.current.date(byAdding: .day, value: 7, to: start) ?? start
        return start...end
    }
    private var cellHeight: CGFloat { 38 }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                header
                grid
                footerHint
            }
            .frame(minWidth: 640, maxWidth: .infinity, maxHeight: .infinity)
            sidePanel
                .frame(minWidth: 220, idealWidth: 250, maxWidth: 320, maxHeight: .infinity)
        }
        .onAppear { agents = LaunchAgentService.listUserAgents() }
        .sheet(isPresented: $showingEditor) {
            JobEditorView(job: editingJob) { saved in if editingJob == nil { store.addJob(saved) } else { store.updateJob(saved) } }
                .environmentObject(store)
                .frame(width: 760, height: 560)
        }
    }

    // MARK: Header + mini month

    private var header: some View {
        HStack(spacing: 10) {
            Button { shiftWeek(-1) } label: { Image(systemName: "chevron.left") }.buttonStyle(.borderless)
            Button("Today") { weekStart = Self.mondayOfWeek(containing: Date()) }
            Button { shiftWeek(1) } label: { Image(systemName: "chevron.right") }.buttonStyle(.borderless)
            Text("When your jobs run").font(.system(size: 17, weight: .semibold))
            Text(weekTitle).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Toggle("System agents", isOn: $showAgents)
                .toggleStyle(.switch).controlSize(.mini)
                .onChange(of: showAgents) { store.showLaunchAgentsOverlay = $0 }
            if store.crontabService.mode == .localFile {
                Label("Local store", systemImage: "externaldrive.badge.person.crop")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var weekTitle: String {
        let f = DateFormatter(); f.dateFormat = "MMM d"
        let end = weekDays.last ?? weekStart
        let sameMonth = Calendar.current.isDate(weekStart, equalTo: end, toGranularity: .month)
        return sameMonth ? "\(f.string(from: weekStart)) – \(end.formatted(.dateTime.day()))"
                         : "\(f.string(from: weekStart)) – \(f.string(from: end))"
    }

    func shiftWeek(_ delta: Int) {
        if let d = Calendar.current.date(byAdding: .day, value: 7 * delta, to: weekStart) { weekStart = d }
    }

    // MARK: Grid

    private var grid: some View {
        ScrollView(.vertical) {
            HStack(alignment: .top, spacing: 0) {
                // Time gutter
                VStack(spacing: 0) {
                    headerRowSpacer
                    ForEach(0..<24, id: \.self) { hour in
                        Text(hourLabel(hour))
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: cellHeight, alignment: .trailing)
                            .offset(y: -5)
                    }
                }
                .padding(.trailing, 4)

                ForEach(Array(weekDays.enumerated()), id: \.offset) { dayIndex, day in
                    dayColumn(dayIndex: dayIndex, day: day)
                }
            }
            .padding(.horizontal, 8)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var headerRowSpacer: some View {
        Text("").frame(height: 34)
    }

    func hourLabel(_ h: Int) -> String {
        let f = DateFormatter(); f.dateFormat = "ha"
        var c = DateComponents(); c.hour = h
        return f.string(from: Calendar.current.date(from: c) ?? Date())
    }

    func dayColumn(dayIndex: Int, day: Date) -> some View {
        let isToday = Calendar.current.isDateInToday(day)
        return VStack(spacing: 0) {
            VStack(spacing: 1) {
                Text(day.formatted(.dateTime.weekday(.narrow)))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isToday ? Color.accentColor : .secondary)
                Text(day.formatted(.dateTime.day()))
                    .font(.system(size: 15, weight: isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? Color.accentColor : .primary)
            }
            .frame(height: 34)
            .frame(maxWidth: .infinity)

            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(0..<24, id: \.self) { hour in
                        cell(dayIndex: dayIndex, hour: hour)
                    }
                }
                blocks(for: day, dayIndex: dayIndex)
                if showAgents && store.showLaunchAgentsOverlay {
                    agentBlocks(for: day)
                }
                nowLine(for: day)
            }
            .frame(maxWidth: .infinity)
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.primary.opacity(0.08)))
        }
        .frame(maxWidth: .infinity)
    }

    func cell(dayIndex: Int, hour: Int) -> some View {
        let key = "\(dayIndex)-\(hour)"
        return Rectangle()
            .fill(hoverTarget == key ? Color.accentColor.opacity(0.14) : Color.clear)
            .frame(maxWidth: .infinity, minHeight: cellHeight)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.primary.opacity(0.06)).frame(height: 1)
            }
            .dropDestination(for: String.self) { items, _ in
                guard let payload = items.first else { return false }
                return handleDrop(payload: payload, dayIndex: dayIndex, hour: hour)
            } isTargeted: { targeted in
                hoverTarget = targeted ? key : (hoverTarget == key ? nil : hoverTarget)
            }
    }

    // MARK: Blocks

    struct Occurrence: Identifiable {
        var id: String { "\(job.id)-\(date.timeIntervalSince1970)" }
        var job: CronJob
        var date: Date
        var dayIndex: Int
    }

    func occurrences(for day: Date, dayIndex: Int) -> [Occurrence] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        let end = cal.date(byAdding: .day, value: 1, to: start) ?? start
        return store.jobs.filter(\.isEnabled).flatMap { job -> [Occurrence] in
            job.schedule.occurrences(in: start...end, calendar: cal)
                .filter { cal.isDate($0, inSameDayAs: day) }
                .map { Occurrence(job: job, date: $0, dayIndex: dayIndex) }
        }
    }

    struct BlockItem: Identifiable {
        var id: String
        var job: CronJob
        var hour: Int
        var minute: Int
        var count: Int
        var dayIndex: Int
    }

    /// Aggregate dense schedules: a job firing 60× in an hour becomes one block
    /// labeled "name ×60" instead of an unreadable pile at the hour's top edge.
    func blockItems(for day: Date, dayIndex: Int) -> [BlockItem] {
        let occs = occurrences(for: day, dayIndex: dayIndex)
        var groups: [String: [Occurrence]] = [:]
        for o in occs {
            let h = Calendar.current.component(.hour, from: o.date)
            groups["\(o.job.id)|\(h)", default: []].append(o)
        }
        var items = groups.values.map { g in
            let first = g.sorted { $0.date < $1.date }.first!
            return BlockItem(id: "\(first.job.id)-\(first.date.timeIntervalSince1970)-\(g.count)",
                             job: first.job,
                             hour: Calendar.current.component(.hour, from: first.date),
                             minute: Calendar.current.component(.minute, from: first.date),
                             count: g.count, dayIndex: dayIndex)
        }.sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
        // Calm calendar: earliest run per job per day only.
        var seenJobs: Set<UUID> = []
        items = items.filter { seenJobs.insert($0.job.id).inserted }
        return items
    }

    @ViewBuilder
    func blocks(for day: Date, dayIndex: Int) -> some View {
        ForEach(blockItems(for: day, dayIndex: dayIndex)) { item in
            blockView(item)
                .offset(y: CGFloat(item.hour) * cellHeight + CGFloat(item.minute) / 60 * cellHeight * 0.5)
        }
    }

    func blockLabel(_ item: BlockItem) -> String {
        let name = item.job.name
        let short = name.count > 16 ? String(name.prefix(15)) + "…" : name
        return item.count > 1 ? "\(short) ×\(item.count)" : short
    }

    func blockView(_ item: BlockItem) -> some View {
        let occ = item
        let payload = "\(occ.job.id.uuidString)|\(occ.dayIndex)|\(occ.minute)" 
        return Button {
            store.selection = [occ.job.id]
        } label: {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 1.5).fill(jobColor(for: occ.job)).frame(width: 3.5)
                Text(blockLabel(occ))
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 5)
            .frame(height: 28)
            .background(jobColor(for: occ.job).opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(jobColor(for: occ.job).opacity(0.35), lineWidth: 1))
            .shadow(radius: 1, y: 1)
        }
        .buttonStyle(.plain)
        .draggable(payload)
        .onDoubleClick {
            editingJob = occ.job; showingEditor = true
        }
        .help(occ.count > 1 ? "\(occ.job.schedule.expression) — runs \(occ.count)× this hour. Drag to reschedule, double-click to edit." : "\(occ.job.schedule.expression) — drag to reschedule, double-click to edit")
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity)
    }

    struct AgentOccurrence: Identifiable {
        var id: String { "\(label)-\(date.timeIntervalSince1970)" }
        var label: String
        var date: Date
    }

    func agentOccurrences(for day: Date) -> [AgentOccurrence] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        let end = cal.date(byAdding: .day, value: 1, to: start) ?? start
        var out: [AgentOccurrence] = []
        for agent in agents {
            for expr in agent.calendarCronEquivalents {
                guard let s = CronSchedule.parse(expr) else { continue }
                for d in s.occurrences(in: start...end, calendar: cal) where cal.isDate(d, inSameDayAs: day) {
                    out.append(AgentOccurrence(label: agent.label, date: d))
                }
            }
        }
        return out
    }

    @ViewBuilder
    func agentBlocks(for day: Date) -> some View {
        var perLabel: [String: Int] = [:]
        let capped = agentOccurrences(for: day).filter { occ in
            let n = perLabel[occ.label, default: 0]
            perLabel[occ.label] = n + 1
            return n < 2
        }
        ForEach(Array(capped.prefix(12))) { occ in
            let hour = Calendar.current.component(.hour, from: occ.date)
            HStack(spacing: 3) {
                Image(systemName: "gearshape").font(.system(size: 7))
                Text(occ.label).font(.system(size: 8)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            .frame(height: 16)
            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(style: StrokeStyle(lineWidth: 1, dash: [3, 2])).foregroundStyle(.secondary.opacity(0.5)))
            .offset(y: CGFloat(hour) * cellHeight + 4)
            .padding(.horizontal, 2)
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    func nowLine(for day: Date) -> some View {
        if Calendar.current.isDateInToday(day) {
            let now = Date()
            let mins = CGFloat(Calendar.current.component(.hour, from: now)) * cellHeight
                + CGFloat(Calendar.current.component(.minute, from: now)) / 60 * cellHeight
            Rectangle().fill(Color.red).frame(height: 1.5)
                .offset(y: mins)
                .allowsHitTesting(false)
        }
    }

    // MARK: Drop handling

    func handleDrop(payload: String, dayIndex: Int, hour: Int) -> Bool {
        let parts = payload.split(separator: "|")
        guard parts.count == 3, let id = UUID(uuidString: String(parts[0])),
              let fromDay = Int(parts[1]), let minute = Int(parts[2]) else { return false }
        let delta = dayIndex - fromDay
        store.reschedule(jobID: id, toHour: hour, minute: minute, weekdayDelta: delta)
        hoverTarget = nil
        return true
    }

    private var footerHint: some View {
        HStack(spacing: 6) {
            Image(systemName: "hand.draw").foregroundStyle(.secondary)
            Text("Tip: drag a job to a new time to move it. Changed your mind? Press ⌘Z to undo.")
                .font(.caption).foregroundStyle(.secondary)
            Text("● scheduled job   ┄ system agent").font(.caption2).foregroundStyle(.secondary)
            if store.canUndo {
                Button("Undo") { store.undo() }.controlSize(.small)
            }
            Spacer()
            Text("Week of \(weekDays.first?.formatted(date: .abbreviated, time: .omitted) ?? "")")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    // MARK: Side panel: mini month + upcoming

    private var sidePanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("UPCOMING").font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(store.upcoming.prefix(8), id: \.date) { item in
                        HStack(spacing: 6) {
                            Circle().fill(jobColor(for: item.job)).frame(width: 7, height: 7)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(item.job.name).font(.caption.weight(.medium)).lineLimit(1)
                                Text(item.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .onTapGesture { store.selection = [item.job.id] }
                    }
                    if store.upcoming.isEmpty {
                        Text("No upcoming runs.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let selected = store.jobs.first(where: { $0.id == store.selection.first }), store.selection.count == 1 {
                    Divider()
                    Text("SELECTED").font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
                    Text(selected.name).font(.headline).lineLimit(1)
                    Text(selected.schedule.expression).font(.system(size: 11, design: .monospaced))
                    Text(selected.schedule.humanDescription).font(.caption).foregroundStyle(.secondary)
                    Text(selected.command).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).lineLimit(3)
                    HStack {
                        Button("Edit…") { editingJob = selected; showingEditor = true }.controlSize(.small)
                        Button("Run Now") { store.runNow(jobID: selected.id) }.controlSize(.small)
                    }
                }
            }
            .padding(12)
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

}

extension View {
    func onDoubleClick(perform action: @escaping () -> Void) -> some View {
        simultaneousGesture(TapGesture(count: 2).onEnded { action() })
    }
}
