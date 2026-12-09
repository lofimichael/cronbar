# Contributing to CronBar

Thanks for helping make scheduled jobs pleasant. CronBar is a zero-dependency Swift/SwiftUI app — if it compiles on macOS 14+, you're in.

## Build & test

```sh
scripts/build-app.sh     # release CronBar.app
swift test               # parser / next-run / drag / NL tests (20+)
open CronBar.app
```

Dev convenience: `CRONBAR_VIEW=calendar|jobs|history|health|templates|launchAgents|backups ./CronBar.app/Contents/MacOS/CronBar` opens a specific view (used for screenshots).

## Ground rules

- **Never lose a crontab line.** Parsing must round-trip comments, env vars, blanks, and unrecognized lines verbatim. Add a round-trip test for parser changes.
- **Back up before write.** Every system-crontab mutation goes through `CrontabService`, which backs up first. Don't call `/usr/bin/crontab` from views.
- **Undo everything.** User-visible mutations should be reversible via the store's undo stack + toast.
- **Two modes, always.** Every UI change must work in **Simple** (plain English, cards, essentials) and **Pro** (dense, mono, full control). Simple must never show `crontab`, `PATH=`, or raw expressions as primary labels.
- **No Windows Task Scheduler cosplay.** No tree "libraries", no Basic/Advanced Task wizard, no Triggers/Actions/Properties tabs. Jobs, schedules, calendar, drag.
- **Next-run math is sacred.** `CronSchedule.nextRuns` has tests for dom/dow OR rule, Feb 29, impossible dates, Sunday=7. Keep them green; add cases for changes.
- Keep dependencies at zero. If you think you need a package, open an issue first.

## Design references

`docs/DESIGN_FROM_CRON.md` maps what users loved about Cron (now Notion Calendar) to CronBar features. When in doubt, ask: *would Raphael Schaad's calendar team ship this interaction?*

## Pull requests

- `swift test` green, app builds via `scripts/build-app.sh`.
- Screenshots for UI changes (both modes if you touched shared views).
- One concern per PR; describe the before/after in plain words.
