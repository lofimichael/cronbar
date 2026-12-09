import SwiftUI

/// First-launch tutorial. Friendly paging (not a wizard): pick Simple or Pro,
/// try typing a schedule like a sentence, learn calendar dragging, done.
/// Playable again anytime from Settings.
struct TutorialView: View {
    @EnvironmentObject var store: CronStore
    @Environment(\.dismiss) var dismiss
    @State private var page = 0
    @State private var tryText = "backup every day at 2am"
    @State private var tryParsed: NaturalLanguage.Parsed?

    private let pageCount = 4

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                welcomePage.tag(0)
                tryItPage.tag(1)
                calendarPage.tag(2)
                finishPage.tag(3)
            }
            .tabViewStyle(.automatic)
            .animation(.easeInOut(duration: 0.25), value: page)

            HStack(spacing: 6) {
                Text("Step \(page + 1) of \(pageCount)")
                    .font(.caption2).foregroundStyle(.secondary)
                Spacer()
                ForEach(0..<pageCount, id: \.self) { i in
                    Circle()
                        .fill(i == page ? Color.accentColor : Color.secondary.opacity(0.35))
                        .frame(width: 7, height: 7)
                }
                Spacer()
            }
            .padding(.bottom, 8)

            HStack {
                if page > 0 {
                    Button("Back") { page -= 1 }
                }
                Spacer()
                if page < pageCount - 1 {
                    Button {
                        page += 1
                    } label: {
                        Text(page == 0 ? "Continue — pick a starting job" : "Continue").padding(.horizontal, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button {
                        finish()
                    } label: {
                        Text("Start using CronBar").padding(.horizontal, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 16)
        }
        .frame(width: 620, height: 520)
        .onAppear { tryParsed = NaturalLanguage.parse(tryText) }
        .onChange(of: tryText) { new in tryParsed = NaturalLanguage.parse(new) }
    }

    func finish() {
        UserDefaults.standard.set(true, forKey: "hasSeenTutorial")
        dismiss()
    }

    // MARK: Pages

    private var welcomePage: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "clock.badge.checkmark")
                    .font(.system(size: 34))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to CronBar")
                        .font(.system(size: 26, weight: .bold))
                    Text("CronBar runs things for you, right on schedule — backups, reminders, cleanups — while you get on with your day.")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("One calm layout — nothing to configure first.")
                .font(.system(size: 15, weight: .semibold))
            featureRow("leaf.fill", "Simple by design", "Big, friendly cards and plain-English schedules. The technical details stay tucked away in Details and the ⌘K menu until you want them.")
            Text("Everything essential is on the main screens. Power tools hide quietly in the ⌘K menu.")
                .font(.caption).foregroundStyle(.secondary)
            Text("CronBar edits your real scheduled jobs. It saves a backup before every change, and ⌘Z undoes mistakes. Jobs run even when CronBar is closed — if your Mac is asleep at run time, macOS skips that run.")
                .font(.callout.weight(.semibold)).foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(24)
    }

    private var tryItPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add a job by typing a sentence")
                .font(.system(size: 22, weight: .bold))
            Text("No codes to memorize. Type what you want in plain words — CronBar figures out the schedule and shows you exactly when it will run before you save.")
                .font(.system(size: 14)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Try it: “weekdays at 9:30am morning brief”", text: $tryText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 15))
                .controlSize(.large)
            HStack(spacing: 6) {
                ForEach(["backup every day at 2am", "every 15 min check mail", "every monday at 3pm cleanup"], id: \.self) { example in
                    Button(example) { tryText = example }
                        .controlSize(.small)
                }
            }
            if let p = tryParsed {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(p.schedule.humanDescription).font(.system(size: 14, weight: .medium))
                        if let next = p.schedule.nextRun(after: Date()) {
                            Text("First run: \(next.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Text(p.schedule.expression)
                            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
            } else {
                Label("Keep typing — CronBar understands “every day at 2am”, “weekdays 9am”, “every 15 min”…", systemImage: "textformat")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("Prefer clicking? The New Job button walks you through friendly choices instead. Either way, you always see the next runs before saving.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(24)
    }

    private var calendarPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("See your whole week at a glance")
                .font(.system(size: 22, weight: .bold))
            Text("Every job appears on the calendar at the moments it will run. Move things around by dragging — just like moving anything else on a calendar.")
                .font(.system(size: 14)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            featureRow("hand.draw.fill", "Drag to reschedule", "Drag a colored block to a new time or day. You’ll see the new schedule right away, and ⌘Z always undoes it.")
            featureRow("clock.badge.checkmark", "Next run, always visible", "The menu bar shows what runs next — no need to open CronBar to check.")
            featureRow("clock.arrow.circlepath", "History you can trust", "See recent runs and their output, import the macOS system log, and spot jobs that quietly stopped working.")
            featureRow("checkmark.shield.fill", "Backups before every change", "CronBar saves a copy of your schedule before it changes anything. Restore any version from Backups in Pro mode.")
            Spacer()
        }
        .padding(24)
    }

    func featureRow(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .foregroundStyle(.tint)
                .frame(width: 32, height: 32)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var finishPage: some View {
        VStack(alignment: .center, spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48)).foregroundStyle(.green)
            Text("You're all set")
                .font(.system(size: 24, weight: .bold))
            Text("One calm layout does it all — plain English up front, details one tap away. Reopen this tour anytime from Settings.")
                .font(.system(size: 14)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                tipRow("⌘K", "Command Palette — every action, one keystroke")
                tipRow("⌘N", "New scheduled job")
                tipRow("⌘2", "Calendar — drag jobs to move them")
                tipRow("⌘Z", "Undo last change")
            }
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            Spacer()
        }
        .padding(24)
    }

    func tipRow(_ keys: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Text(keys).kbdHint(keys)
            Text(text).font(.system(size: 13))
        }
    }
}
