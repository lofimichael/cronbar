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
    @State private var weekCache: [Int: [BlockItem]] = [:]
    @State private var weekAgents: [Int: [AgentOccurrence]] = [:]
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
        .onAppear { agents = LaunchAgentService.listUserAgents(); refreshWeek() }
        .onChange(of: weekStart) { _ in refreshWeek() }
        .onChange(of: store.jobs) { _ in refreshWeek() }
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
                if showAgents && store.showLaunchAgentsOverlay {
                    agentBlocks(dayIndex: dayIndex)
                }
                blocks(for: day, dayIndex: dayIndex)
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

    struct BlockItem: Identifiable {
        var id: String
        var job: CronJob
        var hour: Int
        var minute: Int
        var count: Int
        var dayIndex: Int
        /// Hours spanned when a dense job collapses into one all-day block (>1).
        var spanHours: Int = 1
        var endHour: Int { hour + spanHours }
    }

    /// Aggregate dense schedules from schedule FIELDS only — no per-firing Date
    /// construction (an every-minute job is 1440 Dates/day; field math is O(1)).
    /// Counts are exact except on DST-transition days, where a skipped/repeated
    /// hour can be off by that hour's firings. Acceptable for a glance calendar.
    func blockItems(for day: Date, dayIndex: Int) -> [BlockItem] {
        let cal = Calendar.current
        var items: [BlockItem] = []
        for job in store.jobs where job.isEnabled {
            let sched = job.schedule
            guard !sched.isReboot, sched.dayMatches(day, calendar: cal) else { continue }
            let hours = sched.hour.values.sorted()
            let minutes = sched.minute.values.sorted()
            guard let firstHour = hours.first, let lastHour = hours.last,
                  let firstMinute = minutes.first else { continue }
            if hours.count >= 6 {
                items.append(BlockItem(id: "\(job.id)-span-\(dayIndex)", job: job,
                                       hour: firstHour, minute: firstMinute,
                                       count: hours.count * minutes.count, dayIndex: dayIndex,
                                       spanHours: max(1, lastHour - firstHour + 1)))
            } else {
                for h in hours {
                    items.append(BlockItem(id: "\(job.id)-\(dayIndex)-\(h)", job: job,
                                           hour: h, minute: firstMinute,
                                           count: minutes.count, dayIndex: dayIndex, spanHours: 1))
                }
            }
        }
        return Array(items.sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }.prefix(40))
    }

    /// Recompute the whole week once (on appear / week change / jobs change),
    /// never during layout. Rendering reads the cache only.
    func refreshWeek() {
        var blocks: [Int: [BlockItem]] = [:]
        var agentsByDay: [Int: [AgentOccurrence]] = [:]
        for (idx, day) in weekDays.enumerated() {
            blocks[idx] = blockItems(for: day, dayIndex: idx)
            agentsByDay[idx] = agentOccurrences(for: day)
        }
        weekCache = blocks
        weekAgents = agentsByDay
    }

    /// Greedy lane assignment so simultaneous blocks sit side-by-side
    /// instead of stacking garbled on the same cell. Capped at 3 lanes.
    func assignLanes(_ items: [BlockItem]) -> (lanes: [String: Int], count: Int) {
        var laneEnds: [Int] = []
        var lanes: [String: Int] = [:]
        for item in items {
            if let idx = laneEnds.firstIndex(where: { $0 <= item.hour }) {
                lanes[item.id] = idx; laneEnds[idx] = item.endHour
            } else {
                lanes[item.id] = laneEnds.count; laneEnds.append(item.endHour)
            }
        }
        return (lanes, max(1, laneEnds.count))
    }

    @ViewBuilder
    func blocks(for day: Date, dayIndex: Int) -> some View {
        GeometryReader { geo in
            let items = weekCache[dayIndex] ?? []
            let spans = items.filter { $0.spanHours > 1 }
            let useComposite = spans.count > 3
            let regulars = items.filter { $0.spanHours <= 1 }
            let (lanes, laneCount) = assignLanes(useComposite ? regulars : items)
            let shownLanes = min(laneCount + (useComposite ? 1 : 0), 4)
            let laneWidth = geo.size.width / CGFloat(shownLanes)
            ZStack(alignment: .topLeading) {
                if useComposite, let first = spans.first {
                    compositeStrip(count: spans.count, job: first.job, width: laneWidth,
                                   height: CGFloat(spans.map(\.endHour).max() ?? 24) * cellHeight)
                }
                ForEach(useComposite ? regulars : items) { item in
                    let baseLane = lanes[item.id] ?? 0
                    let lane = (baseLane + (useComposite ? 1 : 0)) % shownLanes
                    let y = CGFloat(item.hour) * cellHeight
                        + (item.spanHours > 1 ? 3 : CGFloat(item.minute) / 60 * cellHeight * 0.5)
                    blockView(item, width: laneWidth)
                        .offset(x: CGFloat(lane) * laneWidth, y: y)
                }
            }
        }
    }

    func blockLabel(_ item: BlockItem) -> String {
        let name = item.job.name
        let short = name.count > 16 ? String(name.prefix(15)) + "…" : name
        if item.spanHours > 1 { return "\(short) · all day ×\(item.count)" }
        return item.count > 1 ? "\(short) ×\(item.count)" : short
    }

    func blockView(_ item: BlockItem, width: CGFloat = 9999) -> some View {
        Group {
            if item.spanHours > 1 {
                spanBlockView(item, width: width)
            } else {
                regularBlockView(item, width: width)
            }
        }
    }

    /// When 4+ jobs run all day, one composite strip replaces the pile:
    /// honest about density, calm to look at. Individual jobs stay in the rail.
    func compositeStrip(count: Int, job: CronJob, width: CGFloat, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            RoundedRectangle(cornerRadius: 1.5).fill(Color.secondary).frame(width: 3.5, height: 18)
            Text("\(count) all-day jobs")
                .font(.system(size: 9.5, weight: .semibold)).lineLimit(2)
            Text("e.g. \(job.name)")
                .font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(5)
        .frame(width: max(40, width - 6), height: max(28, height - 6), alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.92), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.45), lineWidth: 1))
        .help("\(count) jobs run throughout the day. Select one in the list to see its times.")
        .onTapGesture { store.selection = [job.id] }
    }

    /// All-day span block: thin labeled strip. Narrow lanes degrade to a count
    /// badge only (full name lives in the tooltip + selected panel).
    func spanBlockView(_ occ: BlockItem, width: CGFloat) -> some View {
        let payload = "\(occ.job.id.uuidString)|\(occ.dayIndex)|\(occ.minute)"
        let narrow = width < 48
        return Button {
            store.selection = [occ.job.id]
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                RoundedRectangle(cornerRadius: 1.5).fill(jobColor(for: occ.job))
                    .frame(width: 3.5, height: narrow ? 12 : 20)
                if narrow {
                    Text("×\(occ.count)").font(.system(size: 10, weight: .bold))
                } else {
                    Text(blockLabel(occ))
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(5)
            .frame(width: max(34, width - 6), height: CGFloat(occ.spanHours) * cellHeight - 6, alignment: .topLeading)
            .background(jobColor(for: occ.job).opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(jobColor(for: occ.job).opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .draggable(payload)
        .onDoubleClick { editingJob = occ.job; showingEditor = true }
        .help("\(occ.job.schedule.expression) — runs \(occ.count)× across the day. Drag to reschedule, double-click to edit.")
    }

    func regularBlockView(_ item: BlockItem, width: CGFloat) -> some View {
        let occ = item
        let payload = "\(occ.job.id.uuidString)|\(occ.dayIndex)|\(occ.minute)" 
        return Button {
            store.selection = [occ.job.id]
        } label: {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 1.5).fill(jobColor(for: occ.job)).frame(width: 3.5)
                Text(blockLabel(occ))
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(occ.spanHours > 1 ? 3 : 1)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 5)
            .frame(width: max(44, width - 6),
                   height: occ.spanHours > 1 ? CGFloat(occ.spanHours) * cellHeight - 6 : 28,
                   alignment: .topLeading)
            .background(jobColor(for: occ.job).opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(jobColor(for: occ.job).opacity(0.35), lineWidth: 1))
            .shadow(radius: 1, y: 1)
        }
        .buttonStyle(.plain)
        .draggable(payload)
        .onDoubleClick {
            editingJob = occ.job; showingEditor = true
        }
        .help(occ.spanHours > 1 ? "\(occ.job.schedule.expression) — runs \(occ.count)× across the day. Drag to reschedule, double-click to edit." : (occ.count > 1 ? "\(occ.job.schedule.expression) — runs \(occ.count)× this hour. Drag to reschedule, double-click to edit." : "\(occ.job.schedule.expression) — drag to reschedule, double-click to edit"))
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

    func shortAgentLabel(_ label: String) -> String {
        let parts = label.split(separator: ".").map(String.init)
        let base = parts.count > 2 ? parts.dropFirst().joined(separator: ".") : label
        return base.count > 20 ? String(base.prefix(19)) + "…" : base
    }

    @ViewBuilder
    func agentBlocks(dayIndex: Int) -> some View {
        var perLabel: [String: Int] = [:]
        let capped = (weekAgents[dayIndex] ?? []).filter { occ in
            let n = perLabel[occ.label, default: 0]
            perLabel[occ.label] = n + 1
            return n < 2
        }
        ForEach(Array(capped.prefix(12))) { occ in
            let hour = Calendar.current.component(.hour, from: occ.date)
            HStack(spacing: 3) {
                Image(systemName: "gearshape").font(.system(size: 7))
                Text(shortAgentLabel(occ.label)).font(.system(size: 8)).lineLimit(1)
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
                    ForEach(store.upcoming.prefix(8)) { item in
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
                    Text(selected.schedule.humanDescription).font(.callout.weight(.medium))
                    Text(selected.schedule.expression).font(.system(size: 10, design: .monospaced)).foregroundStyle(.tertiary)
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
