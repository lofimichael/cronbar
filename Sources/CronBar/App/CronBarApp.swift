import SwiftUI

@main
struct CronBarApp: App {
    @StateObject private var store = CronStore()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1180, height: 720)
        .commands {
            CronBarCommands(store: store)
        }

        MenuBarExtra("CronBar", systemImage: "clock.badge.checkmark") {
            MenuBarView()
                .environmentObject(store)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Native menu commands own the global shortcuts (⌘1–7 views, ⌘K palette,
/// ⌘Z undo, ⌘D duplicate, ⌘⏎ run now, ⌫ delete) so text fields keep focus.
struct CronBarCommands: Commands {
    var store: CronStore

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Job…") {
                NotificationCenter.default.post(name: Notification.Name("CronBarNewJob"), object: nil)
            }
            .keyboardShortcut("n", modifiers: [.command])

            Button("Command Palette…") { store.isPalettePresented = true }
                .keyboardShortcut("k", modifiers: [.command])
        }

        CommandMenu("Views") {
            ForEach(Array(CronView.sidebarViews.enumerated()), id: \.element.id) { idx, view in
                Button(view.label) { store.view = view }
                    .keyboardShortcut(KeyEquivalent(Character("\(idx + 1)")), modifiers: [.command])
            }
            Button("LaunchAgents") { store.view = .launchAgents }
            Divider()
            Button("Edit Raw Crontab…") {
                NotificationCenter.default.post(name: Notification.Name("CronBarRawEditor"), object: nil)
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
        }

        CommandGroup(after: .undoRedo) {
            Button("Run Selected Job Now") {
                if let id = store.selection.first { store.runNow(jobID: id) }
            }
            .keyboardShortcut(.return, modifiers: [.command])
            .disabled(store.selection.count != 1)

            Button("Duplicate Selected") { store.duplicateJobs(ids: store.selection) }
                .keyboardShortcut("d", modifiers: [.command])
                .disabled(store.selection.isEmpty)

            Button("Delete Selected") { store.deleteJobs(ids: store.selection) }
                .keyboardShortcut(.delete, modifiers: [.command])
                .disabled(store.selection.isEmpty)
        }

        CommandGroup(replacing: .appSettings) {
            SettingsLinkHolder(store: store)
        }
    }
}

struct SettingsLinkHolder: View {
    var store: CronStore
    var body: some View {
        Button("Settings…") { store.showSettings = true }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: CronStore
    @Environment(\.dismiss) var dismiss
    @AppStorage("shellPath") private var shellPath = "/bin/zsh"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Settings").font(.headline)
            HStack {
                Button("Show tutorial again") {
                    UserDefaults.standard.set(false, forKey: "hasSeenTutorial")
                    dismiss()
                    NotificationCenter.default.post(name: Notification.Name("CronBarShowTutorial"), object: nil)
                }
                .controlSize(.small)
                Spacer()
            }
            Divider()
            LabeledContent("Shell for Run Now") {
                TextField("/bin/zsh", text: $shellPath)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
                    .onChange(of: shellPath) { store.shellPath = $0 }
            }
            Divider()
            Text("Crontab binary: /usr/bin/crontab · Mode: \(store.crontabService.mode == .system ? "system user crontab" : "local store (system unreachable)")")
                .font(.caption).foregroundStyle(.secondary)
            Text("Store file: \(store.crontabService.supportDirectory.path)")
                .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled)
            Spacer()
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
    }
}
