# CronBar

**A native macOS app that treats your crontab with the same love Cron (now Notion Calendar) brought to calendars.**

Your schedule, at a glance: every job, when it next runs, when it last ran, what's broken — and a week calendar you can *drag* to reschedule. Backups before every change, undo for everything, no account, no network required. One calm layout: plain English up front, details one tap away.

![Jobs](assets/jobs-pro.png)

## Why CronBar exists

Cron the calendar earned a cult following for being keyboard-first, blazing fast, beautiful, and quietly opinionated — a `⌘K` menu that reaches everything, natural-language creation, overlaid sources in one timeline, a menu-bar presence, and editing with live preview. CronBar applies that same care to the *other* cron: the one hiding your scheduled jobs in `crontab -e`, where a typo silently breaks your backup.

See [docs/DESIGN_FROM_CRON.md](docs/DESIGN_FROM_CRON.md) for the research behind every design decision.

## Features

- **Jobs at a glance** — name, schedule, next run (live countdown), command, on/off. Filter with `⌘F`, bulk enable/disable/duplicate/delete.
- **The Workshop** — 100 prebuilt jobs (8 shelves: Backups, Cleanup, Developer, System care, Agents & AI, Files & media, Notifications, Health monitors), each with its own icon, plain-English promise, and inspectable shell code. Deleting jobs are flagged honestly. "Add job…" opens the editor prefilled.
- **Week calendar with drag-to-reschedule** — every job plotted at its real fire times; drag a block to a new hour or day and the cron expression rewrites itself (with an undo toast). Dense jobs aggregate honestly (`sleep ×60`). LaunchAgent schedules overlay as dashed ghosts.
- **Natural-language quick add** — type `backup every day at 2am`, `weekdays 9:30am standup ping`, `every 15 min check mail` and watch it parse, with the next runs previewed before you save.
- **Command Palette (`⌘K`)** — fuzzy-find any job or action; shortcut hints right-aligned, Cron-style.
- **Live-preview editor** — visual schedule builder (Every/Daily/Weekly/Monthly/Yearly/At startup) plus a raw expression mode (`*/15`, `9-17`, `1-5`, `jan`, `mon`, `@daily`…), with next-5-runs, human description, DST warnings, and PATH sanity checks updating as you type.
- **Health Check** — duplicates, dead commands, impossible schedules (Feb 31?), missing log directories, chatty every-minute jobs with nowhere for output to go — with one-click fixes.
- **History** — runs launched from CronBar (with captured output and exit codes), entries imported from the macOS system log, and computed occurrences clearly labeled as such.
- **Backups & reset** — a timestamped backup before *every* system-crontab write; restore any of them. Clean (dedupe + normalize) and Reset (with confirm) built in.
- **LaunchAgents mirror** — browse `~/Library/LaunchAgents`, see their calendar schedules as cron equivalents, convert agent → cron job, export cron job → `.plist`.
- **Menu bar** — next firing countdown, next five runs, Run Now, and quick-add without opening the window.
- **Raw crontab editor** — full-file editing for when you want the text, the way `crontab -e` users expect. Unparseable lines are preserved verbatim, never silently dropped.
- **One calm layout** — a short first-launch tutorial, then everything essential on the main screens. Power tools (raw expressions, LaunchAgents, full backup history) hide quietly in Details disclosures and the `⌘K` menu instead of competing for attention. Deliberately *not* a Windows Task Scheduler clone: no tree library, no create-task wizard, no trigger/action properties dialog. Just jobs, a calendar, and schedules.

![Calendar](assets/calendar-pro.png)

## Quick start

### Download

Grab `CronBar.dmg` from [Releases](https://github.com/lofimichael/cronbar/releases), drag to Applications. Requires macOS 14+. The build is ad-hoc signed: on first launch, right-click → Open if Gatekeeper warns (or `xattr -dr com.apple.quarantine /Applications/CronBar.app`).

### Build from source

```sh
git clone https://github.com/lofimichael/cronbar.git
cd cronbar
scripts/build-app.sh          # → ./CronBar.app (release, ad-hoc signed)
open CronBar.app
scripts/make-dmg.sh           # → ./CronBar.dmg (drag-to-Applications)
```

Requirements: macOS 14+, Xcode 15+ (Swift 5.9+). Zero third-party dependencies — pure Swift + SwiftUI.

### Run the tests

```sh
swift test
```

## Keyboard shortcuts

| Keys | Action |
|---|---|
| `⌘K` | Command Palette |
| `⌘N` | New job |
| `⌘1`–`⌘6` | Scheduled Jobs / Calendar / History / Needs attention / Workshop / Backups |
| `⌘F` | Filter jobs |
| `⌘⏎` | Run selected job now |
| `⌘D` | Duplicate selected |
| `⌘Z` | Undo last change |
| `⌘⌫` | Delete selected |

## How it treats your crontab (safety model)

- CronBar reads/writes *your* user crontab via `/usr/bin/crontab` — the real thing, not a shadow copy. `crontab -l` always shows what CronBar sees.
- Every write is preceded by a timestamped backup in `~/Library/Application Support/CronBar/backups/` (restore from the Backups view).
- Parsing is lossless: comments, blank lines, `PATH=`/`MAILTO=` and even unrecognized lines round-trip verbatim unless you edit that job.
- If the system crontab is unreachable (e.g. sandboxed dev), CronBar falls back to a clearly-labeled local store and says so in the sidebar — it never silently pretends.
- No network permission is needed to use the app. No account. No telemetry.

## One calm layout

![Jobs](assets/jobs-simple.png)

A short first-launch tutorial (replayable from Settings) teaches the whole app: pick a thing, pick a time, preview exactly when it runs. The jobs list is roomy cards with plain-English schedules ("Every Sunday at 3:00 AM") and next-run pills; the calendar is titled *When your jobs run*; health problems land in a plain-English **Needs attention** inbox. Raw cron expressions, environment variables, and LaunchAgents live behind Details disclosures and the `⌘K` palette — powerful, but they never shout over the job in front of you.

## Project layout

```
Sources/CronBar/
  App/        @main app, menu commands, settings
  Models/     CronSchedule (parse/next-run/humanize), CronJob, CrontabDocument (lossless), History
  Services/   CrontabService (real crontab + backups), TemplateLibrary (The Workshop, generated), HistoryStore + system-log import,
              HealthChecker, LaunchAgentService, NaturalLanguage quick-add parser, Templates
  Store/      CronStore (state, undo, apply — single-mode app)
  Views/      Jobs + inspector, Calendar (drag/drop), Editor, Palette, Tutorial, MenuBar, …
Tests/        Parser, next-run/DST-adjacent rules, drag math, document round-trip, NL parsing
scripts/      build-app.sh, make-dmg.sh
docs/         DESIGN_FROM_CRON.md — the Cron-calendar research behind the design
examples/     demo.crontab
website/      Promo page (coming with the first release)
```

## Cron expression support

Standard 5 fields (`*`, lists `1,15`, ranges `9-17`, steps `*/15` / `2-10/2`), names (`jan`–`dec`, `sun`–`sat`; Sunday as `0` or `7`), macros (`@hourly @daily @midnight @weekly @monthly @yearly @annually @reboot`), env assignments, comments, and disabled (`#`-commented) jobs. The classic dom/dow OR rule is implemented correctly. Dragging a calendar block pins minute/hour to the drop time and shifts a fixed weekday set by the day delta — the toast always shows `old → new`, and `⌘Z` undoes it.

## License

MIT — see [LICENSE](LICENSE). Made with care for people who run things on schedule.
