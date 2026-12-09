# What users loved about Cron (now Notion Calendar) — and how CronBar applies it

Cron was founded by Raphael Schaad in 2019 (YC W20), acquired by Notion on
9 June 2022, and relaunched as Notion Calendar on 17 January 2024. It earned a
cult following among developers and power users as "a Superhuman for Google
Calendar". This doc records what people actually praised, and the CronBar
equivalent of each. Sources are listed at the bottom.

## What users loved about Cron

1. **Keyboard-first, everything has a key.** `⌘K` opens a command menu that
   reaches any action; `F` starts a quick event; `S` shares availability;
   `⌃⌘K` drops a mini calendar from the menu bar. Reviewers repeat: "the whole
   calendar can be accessed with your keyboard", "keyboard shortcuts are
   everywhere — create events, switch views, find time slots without touching
   your mouse."
2. **Blazing fast, native, fluid.** "Fast performance" is a top Product Hunt
   pro; reviews stress smooth animations and that every millisecond matters.
   Schaad's pedigree (Flipboard, iA Writer) shows in typography treated as a
   first-class interface material.
3. **Command menu + natural language creation.** Hit a shortcut and schedule
   with natural language; search events and people from the same menu.
4. **Overlays: many sources, one view.** Multiple Google/Outlook/iCloud
   accounts sit color-coded in one sidebar and stack into a single week view;
   up to 20 Notion databases overlay next to meetings. Show/hide per source.
5. **Time zones side by side.** Stack several zones, world-clock style; the
   app offers to switch zone when travel is detected.
6. **Menu-bar presence.** Next event + one-click join from the menu bar,
   without opening the full app in the middle of focus.
7. **Share availability as plain text.** Press `S`, drag across slots, get a
   copy-pasteable text block — no link click required.
8. **Drag with live preview.** Drag an event (or a person into the calendar);
   changing duration/day updates the week view in real time *before* you hit
   Enter. The inspector column edits details while the grid reflects changes.
9. **Calm, minimal chrome.** Tiny month mini-calendar in the corner, sidebar
   source list, zero extraneous UI. Design coverage calls out monospaced
   shortcut hints elevated to first-class UI citizens and surgical accent
   colors on a restrained canvas.
10. **Templates and speed of capture.** Meeting templates, instant updates,
    free forever for solo users, no account wall.

## CronBar translation (this app)

| Cron love | CronBar equivalent |
|---|---|
| `⌘K` command menu reaches any action | **Command Palette (`⌘K`)**: fuzzy-find jobs, run any action (add, run now, toggle, reschedule presets, switch views, backup, export). Shortcut hints right-aligned in mono, Cron-style. |
| Natural-language scheduling | **Quick Add NL field**: "backup every day at 2am", "weekdays 9:30am standup ping", "every 15 min check mail" → parsed schedule with live preview before saving. `NLParser` in `Services/NaturalLanguage.swift`. |
| Everything has a key | `⌘N` new job · `⌘K` palette · `⌘1–5` views · `⌘F` filter · `⌘⏎` run selected now · `⌘Z` undo · `⌫` delete · `⌘D` duplicate · spaces/mono hints in menus. |
| Overlaid sources, one timeline | **Week timeline overlays** crontab jobs (solid, tag-colored) + LaunchAgent calendar occurrences (ghosted/hatched) + templates. Per-source visibility toggles in sidebar. |
| Time zones side by side | Next-run shown in local time **and UTC** toggle; **DST-crossing badge** when the next run spans a DST transition (the cron user's silent killer). |
| Menu-bar presence | **MenuBarExtra**: next run countdown, next five firings, Run Now, NL Quick Add, open app. The app is named for this bar. |
| Share availability text | **Share schedule**: copies a human-readable summary ("`backup` — daily 02:00, next Tue 12 May…") and exports an `.ics` of upcoming occurrences per job. |
| Drag with live preview + inspector | **Drag blocks on the week grid** to reschedule (hour/minute + weekday shift, documented semantics) with an undo toast; **inspector edits preview next 5 runs live** before commit. |
| Mini month calendar | Mini month picker pinned in the Calendar view; click a day to jump the week. |
| Templates | Built-in + user templates (Daily backup, Weekday brief, Hourly sync…), insertable from palette/sidebar/templates view. |
| Fast, calm, typographic | Native SwiftUI, instant search, mono cron expressions, restrained tag colors, no account, no network permission needed to work. |

## Sources

- TechCrunch, "Cron is a new calendar app following in Sunrise's footsteps" (2021-11-18) — command menu, natural language, share availability, inspector live updates, mini month view.
- Aiignitions review of Notion Calendar (Dec 2026) — `⌘K`/`F`/`S`/`⌃⌘K`, TZ stacking, multi-account overlay, menu-bar join, free solo tier.
- Product Hunt Cron reviews — pros: beautiful design (20), multi-account (10), fast performance (9), sharing availability (9); reviewer quotes on keyboard access.
- WhaleSync / Indie Hackers next-gen calendar roundups (2022) — "feels the most like Superhuman", clean/fast/keyboard shortcuts, plain-text availability.
- Design coverage (Curio, CrowsEye) — mono shortcut hints as first-class UI, surgical accent colors, Schaad's Flipboard/iA Writer pedigree.
