import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: CronStore
    @State private var showingEditor = false
    @State private var editingJob: CronJob?
    @State private var showingRawEditor = false
    @State private var showingTutorial = false

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detail
                .toolbar { toolbarContent }
        }
        .frame(minWidth: 980, minHeight: 620)
        .overlay(alignment: .bottom) { toastBar }
        .sheet(isPresented: $store.showSettings) {
            SettingsView().environmentObject(store).frame(width: 480, height: 400)
        }
        .sheet(isPresented: $store.isPalettePresented) {
            CommandPaletteView()
                .environmentObject(store)
                .frame(width: 640, height: 460)
        }
        .sheet(isPresented: $showingEditor) {
            JobEditorView(job: editingJob) { saved in
                if editingJob == nil { store.addJob(saved) } else { store.updateJob(saved) }
            }
            .environmentObject(store)
            .frame(width: 760, height: 560)
        }
        .sheet(isPresented: $showingRawEditor) {
            RawCrontabEditorView()
                .environmentObject(store)
                .frame(width: 760, height: 520)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CronBarNewJob"))) { _ in
            editingJob = nil; showingEditor = true
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CronBarEditSelected"))) { _ in
            if let id = store.selection.first, let job = store.jobs.first(where: { $0.id == id }) {
                editingJob = job; showingEditor = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CronBarRawEditor"))) { _ in
            showingRawEditor = true
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CronBarReload"))) { _ in
            store.reloadFromService()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CronBarShowTutorial"))) { _ in
            showingTutorial = true
        }
        .sheet(isPresented: $showingTutorial) {
            TutorialView().environmentObject(store)
        }
        .onAppear {
            if !UserDefaults.standard.bool(forKey: "hasSeenTutorial") {
                showingTutorial = true
            }
            if !CronView.sidebarViews.contains(store.view) { store.view = .jobs }
        }
        // Global shortcuts (⌘1–7, ⌘Z, ⌘D, ⌘↩, ⌘K) live in the app menu
        // Commands — see CronBarApp — so text-field focus is never stolen.
    }

    // MARK: Sidebar

    private var sidebar: some View {
        List(CronView.sidebarViews, selection: Binding(
            get: { store.view },
            set: { if let v = $0 { store.view = v } }
        )) { view in
            sidebarRow(view)
                .tag(view)
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        .navigationTitle("CronBar")
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                Button { store.showSettings = true } label: {
                    Label("Settings", systemImage: "gearshape")
                        .font(.caption2)
                }
                .buttonStyle(.plain)
                modeBanner
                if let next = store.nextRunJob, let date = next.nextRun {
                    HStack(spacing: 5) {
                        Image(systemName: "clock.fill").font(.system(size: 10))
                        Text("\(next.name) · \(date.formatted(date: .omitted, time: .shortened))")
                            .font(.caption2).lineLimit(1)
                    }
                    .foregroundStyle(.secondary)
                    .help("Next run across all jobs")
                }
                Text("\(store.jobs.filter(\.isEnabled).count) active · \(store.jobs.count - store.jobs.filter(\.isEnabled).count) disabled")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(10)
        }
    }

    private func badge(for view: CronView) -> Int? {
        switch view {
        case .health:
            let errors = store.healthIssues.filter { $0.severity == .error }.count
            return errors > 0 ? errors : nil
        case .jobs:
            return nil // count badge crowds the sidebar; the NEXT RUN card carries glance value
        default:
            return nil
        }
    }

    @ViewBuilder
    private func sidebarRow(_ view: CronView) -> some View {
        // Single sidebar treatment: friendly icon chips, larger type, roomier rows.
        HStack(spacing: 10) {
            Image(systemName: view.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(viewTint(view), in: RoundedRectangle(cornerRadius: 8))
            Text(view.label)
                .font(.system(size: 14, weight: .medium))
            Spacer()
            if let n = badge(for: view) {
                Text("\(n)")
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Color.primary.opacity(0.10), in: Capsule())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    func viewTint(_ view: CronView) -> Color {
        // One graphite family; saturation is reserved for "needs attention".
        if view == .health, !store.healthIssues.isEmpty { return .orange }
        return Color(nsColor: .controlColor)
    }

    @ViewBuilder
    private var modeBanner: some View {
        if store.crontabService.mode == .localFile {
            HStack(spacing: 6) {
                Text("Demo mode")
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                Button("Install") { store.installToSystemCrontab() }
                    .controlSize(.mini).buttonStyle(.borderless)
            }
        } else {
            Text("Real crontab · connected")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        switch store.view {
        case .jobs: JobListView()
        case .calendar: CalendarView()
        case .history: HistoryView()
        case .health: HealthView()
        case .templates: TemplatesView()
        case .launchAgents: LaunchAgentsView()
        case .backups: BackupsView()
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { store.isPalettePresented = true } label: {
                Label("Command Palette", systemImage: "command")
            }
            .help("Command Palette (⌘K)")
            .kbdHint("⌘K")
        }
        // One primary create path lives on the Jobs screen (attention economy).
    }

    @ViewBuilder
    private var toastBar: some View {
        if let toast = store.toast {
            HStack(spacing: 10) {
                Image(systemName: toast.undoable ? "checkmark.circle.fill" : "info.circle.fill")
                    .foregroundStyle(toast.undoable ? Color.green : Color.accentColor)
                Text(toast.message).font(.callout).lineLimit(2)
                if toast.undoable, store.canUndo {
                    Button("Undo") { store.undo() }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                        .keyboardShortcut("z", modifiers: [.command])
                }
                Button { store.toast = nil } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.12)))
            .shadow(radius: 12, y: 4)
            .padding(.bottom, 14)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .animation(.spring(duration: 0.35), value: toast.id)
        }
    }
}
