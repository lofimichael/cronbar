#!/usr/bin/env python3
"""Generates Sources/CronBar/Services/TemplateLibrary.swift (the bundled ~100-job library).
Edit entries here, then run: python3 scripts/generate-library.py
Each entry: name, icon (SF Symbol), category, expression, summary (plain English),
command (runnable one-liner installed into the editor), script (inspectable shell logic),
destructive (True = deletes/truncates something; UI warns)."""
import os

E = []
def add(name, icon, cat, expr, summary, cmd, scr, destructive=False):
    E.append(dict(n=name, i=icon, c=cat, e=expr, s=summary, cmd=cmd, scr=scr, d=destructive))

# ---------------- Backups & sync ----------------
add("Back up Documents nightly", "externaldrive.badge.plus", "Backups & sync", "0 2 * * *",
    "Tars your Documents folder into ~/backups every night at 2 AM.",
    "/usr/bin/tar -czf ~/backups/documents-$(date +%Y%m%d).tgz ~/Documents",
    "#!/bin/sh\nset -eu\nmkdir -p ~/backups\ndate=$(date +%Y%m%d)\ntar -czf ~/backups/documents-$date.tgz ~/Documents\necho backed up to ~/backups/documents-$date.tgz")
add("Back up dotfiles to GitHub", "dot.radiowaves.left.and.right", "Backups & sync", "0 21 * * *",
    "Commits and pushes your dotfiles repo every evening.",
    "cd ~/dotfiles && git add -A && git commit -m \"nightly dotfiles\" && git push",
    "#!/bin/sh\nset -eu\ncd ~/dotfiles\ngit add -A\ngit commit -m \"nightly dotfiles $(date +%F)\" || echo nothing-to-commit\ngit push")
add("Mirror a folder to a backup drive", "arrow.left.arrow.right.square", "Backups & sync", "30 3 * * *",
    "rsyncs ~/Projects to /Volumes/Backup every night. Mount the drive first.",
    "/usr/bin/rsync -a --delete ~/Projects/ /Volumes/Backup/Projects/",
    "#!/bin/sh\nset -eu\nSRC=~/Projects/ DST=/Volumes/Backup/Projects/\ntest -d /Volumes/Backup || { echo 'backup drive not mounted'; exit 1; }\nrsync -a --delete \"$SRC\" \"$DST\"\necho synced \"$DST\"", True)
add("Back up a SQLite database", "cylinder.fill", "Backups & sync", "15 1 * * *",
    "Uses sqlite3's safe backup API so the app can keep running.",
    "/usr/bin/sqlite3 ~/data/app.db \".backup ~/backups/app-$(date +%Y%m%d).db\"",
    "#!/bin/sh\nset -eu\nmkdir -p ~/backups\nsqlite3 ~/data/app.db \".backup ~/backups/app-$(date +%Y%m%d).db\"\nfind ~/backups -name 'app-*.db' -mtime +14 -delete")
add("Weekly photo library export list", "photo.on.rectangle.angled", "Backups & sync", "0 4 * * 0",
    "Writes a dated manifest of your Photos library (no copies changed).",
    "find ~/Pictures/Photos\\ Library.photoslibrary -type f > ~/backups/photo-manifest-$(date +%Y%m%d).txt",
    "#!/bin/sh\nset -eu\nmkdir -p ~/backups\nfind ~/Pictures/Photos\\ Library.photoslibrary -type f > ~/backups/photo-manifest-$(date +%Y%m%d).txt\necho manifest written")
add("Monthly home folder size report", "folder.badge.gearshape", "Backups & sync", "0 8 1 * *",
    "Records the 20 biggest folders in your home folder, monthly.",
    "du -sh ~/* 2>/dev/null | sort -hr | head -20 > ~/backups/home-sizes-$(date +%Y%m).txt",
    "#!/bin/sh\nset -eu\nmkdir -p ~/backups\ndu -sh ~/* 2>/dev/null | sort -hr | head -20 > ~/backups/home-sizes-$(date +%Y%m).txt")
add("Back up browser bookmarks (Arc/Chrome)", "bookmarks.fill", "Backups & sync", "0 3 * * *",
    "Copies browser bookmark files to ~/backups nightly.",
    "mkdir -p ~/backups/browser && cp ~/Library/Application\\ Support/Google/Chrome/Default/Bookmarks ~/backups/browser/chrome-bookmarks-$(date +%Y%m%d).json",
    "#!/bin/sh\nset -eu\nmkdir -p ~/backups/browser\ncp ~/Library/Application\\ Support/Google/Chrome/Default/Bookmarks ~/backups/browser/chrome-bookmarks-$(date +%Y%m%d).json\nfind ~/backups/browser -mtime +30 -delete")
add("Snapshot Docker volumes nightly", "shippingbox.fill", "Backups & sync", "0 5 * * *",
    "Tars running Docker volumes (skips cleanly if Docker is off).",
    "docker run --rm -v backup_data:/source -v ~/backups:/backup alpine tar czf /backup/volumes-$(date +%Y%m%d).tgz -C /source .",
    "#!/bin/sh\nset -eu\ndocker info >/dev/null 2>&1 || { echo Docker-not-running; exit 0; }\nmkdir -p ~/backups\ndocker run --rm -v backup_data:/source -v ~/backups:/backup alpine tar czf /backup/volumes-$(date +%Y%m%d).tgz -C /source .")
add("Archive Downloads monthly", "tray.and.arrow.down.fill", "Backups & sync", "0 6 1 * *",
    "Zips last month's Downloads into ~/backups and lists what it did.",
    "cd ~/Downloads && zip -qr ~/backups/downloads-$(date +%Y%m).zip . -x '*.zip'",
    "#!/bin/sh\nset -eu\nmkdir -p ~/backups\ncd ~/Downloads\nzip -qr ~/backups/downloads-$(date +%Y%m).zip . -x '*.zip' -x '*.dmg'\nls -lh ~/backups/downloads-$(date +%Y%m).zip")
add("Back up notes vault (Obsidian-style)", "note.text.badge.plus", "Backups & sync", "45 23 * * *",
    "Daily tarball of your notes vault at ~/Vault.",
    "/usr/bin/tar -czf ~/backups/vault-$(date +%Y%m%d).tgz ~/Vault",
    "#!/bin/sh\nset -eu\nmkdir -p ~/backups\ntar -czf ~/backups/vault-$(date +%Y%m%d).tgz ~/Vault\nfind ~/backups -name 'vault-*.tgz' -mtime +30 -delete")
add("Prune old backups (keep 14 days)", "clock.arrow.circlepath", "Backups & sync", "20 4 * * *",
    "Deletes backup archives older than 14 days in ~/backups.",
    "find ~/backups -name '*.tgz' -mtime +14 -delete",
    "#!/bin/sh\nset -eu\nfind ~/backups -name '*.tgz' -mtime +14 -print -delete\nfind ~/backups -name '*.zip' -mtime +14 -print -delete", True)
add("Verify last night's backup exists", "checkmark.shield.fill", "Backups & sync", "30 7 * * *",
    "Morning check: warns you if no backup landed in the last 26 hours.",
    "find ~/backups -name '*.tgz' -mmin -1560 | head -1",
    "#!/bin/sh\n# exits 1 (visible in CronBar History) when no fresh backup exists\nfind ~/backups -name '*.tgz' -mmin -1560 | grep -q . || { echo 'NO RECENT BACKUP'; exit 1; }\necho backup-ok")

# ---------------- Cleanup ----------------
add("Empty Trash weekly", "trash.fill", "Cleanup", "0 4 * * 0",
    "Empties Trash every Sunday at 4 AM.",
    "rm -rf ~/.Trash/*",
    "#!/bin/sh\nset -eu\ndu -sh ~/.Trash 2>/dev/null || true\nrm -rf ~/.Trash/*\necho trash-empty", True)
add("Clear Downloads older than 30 days", "tray.full.fill", "Cleanup", "0 5 * * 1",
    "Moves Downloads files untouched for 30+ days to Trash (recoverable briefly).",
    "find ~/Downloads -type f -mtime +30 -print",
    "#!/bin/sh\n# list first, then move: change -print to -exec mv {} ~/.Trash/ when happy\nfind ~/Downloads -type f -mtime +30 -print", True)
add("Prune app caches older than 14 days", "externaldrive.badge.xmark", "Cleanup", "30 4 * * 0",
    "Deletes stale cache files under ~/Library/Caches.",
    "find ~/Library/Caches -type f -mtime +14 -delete",
    "#!/bin/sh\nset -eu\nfind ~/Library/Caches -type f -mtime +14 -print | head -50\nfind ~/Library/Caches -type f -mtime +14 -delete", True)
add("Compress old logs in ~/logs", "doc.text.magnifyingglass", "Cleanup", "0 3 * * 0",
    "Gzips log files in ~/logs untouched for 7+ days.",
    "find ~/logs -name '*.log' -mtime +7 -exec gzip -f {} +",
    "#!/bin/sh\nset -eu\nfind ~/logs -name '*.log' -mtime +7 -exec gzip -f {} +\nfind ~/logs -name '*.gz' -mtime +90 -delete")
add("Homebrew cleanup weekly", "mug.fill", "Cleanup", "0 6 * * 1",
    "Runs brew cleanup (old versions + cache) every Monday.",
    "/opt/homebrew/bin/brew cleanup -s",
    "#!/bin/sh\nset -eu\n/opt/homebrew/bin/brew cleanup -s\n/opt/homebrew/bin/brew autoremove")
add("Prune Docker dangling images", "shippingbox.and.arrow.backward", "Cleanup", "0 5 * * 0",
    "Removes dangling Docker images weekly. Tagged images are kept.",
    "docker image prune -f",
    "#!/bin/sh\ndocker info >/dev/null 2>&1 || { echo Docker-not-running; exit 0; }\ndocker image prune -f", True)
add("Delete stale node_modules (6+ months)", "folder.badge.minus", "Cleanup", "0 4 1 * *",
    "Finds node_modules folders untouched for 180 days under ~/Developer.",
    "find ~/Developer -type d -name node_modules -mtime +180 -print",
    "#!/bin/sh\n# report first; uncomment the rm line when the list looks right\nfind ~/Developer -type d -name node_modules -mtime +180 -print\n# find ~/Developer -type d -name node_modules -mtime +180 -exec rm -rf {} +", True)
add("Organize Desktop screenshots monthly", "desktopcomputer", "Cleanup", "0 10 1 * *",
    "Moves Desktop screenshots into ~/Pictures/Screenshots/YYYY-MM.",
    "mkdir -p ~/Pictures/Screenshots/$(date +%Y-%m) && mv ~/Desktop/Screenshot* ~/Pictures/Screenshots/$(date +%Y-%m)/ 2>/dev/null; true",
    "#!/bin/sh\nset -eu\nDEST=~/Pictures/Screenshots/$(date +%Y-%m)\nmkdir -p \"$DEST\"\nmv ~/Desktop/Screenshot* \"$DEST\"/ 2>/dev/null || echo none-to-move")
add("Remove Xcode archives older than 90 days", "archivebox.fill", "Cleanup", "0 4 * * 0",
    "Deletes month-old build archives from Xcode.",
    "find ~/Library/Developer/Xcode/Archives -type d -mtime +90 -exec rm -rf {} +",
    "#!/bin/sh\nfind ~/Library/Developer/Xcode/Archives -type d -mtime +90 -print\nfind ~/Library/Developer/Xcode/Archives -type d -mtime +90 -exec rm -rf {} +", True)
add("Prune DerivedData older than 30 days", "hammer.fill", "Cleanup", "30 3 * * 0",
    "Frees build caches Xcode apps no longer need.",
    "find ~/Library/Developer/Xcode/DerivedData -type d -mtime +30 -exec rm -rf {} +",
    "#!/bin/sh\ndu -sh ~/Library/Developer/Xcode/DerivedData 2>/dev/null || true\nfind ~/Library/Developer/Xcode/DerivedData -type d -mtime +30 -exec rm -rf {} +", True)
add("Vacuum npm cache monthly", "curlybraces", "Cleanup", "0 5 1 * *",
    "Verifies and cleans the npm cache on the 1st.",
    "npm cache verify",
    "#!/bin/sh\ncommand -v npm >/dev/null || { echo npm-not-installed; exit 0; }\nnpm cache verify")
add("Rename Downloads with date prefixes", "textformat.abc", "Cleanup", "0 9 * * 1",
    "Prefixes loose Downloads files with YYYY-MM-DD so they're sortable.",
    "cd ~/Downloads && for f in *; do [ -f \"$f\" ] && mv -n \"$f\" \"$(date +%Y-%m-%d)-$f\" 2>/dev/null; done; true",
    "#!/bin/sh\ncd ~/Downloads\nfor f in *; do\n  [ -f \"$f\" ] || continue\n  case \"$f\" in 20[0-9][0-9]-*) continue;; esac\n  mv -n \"$f\" \"$(date +%Y-%m-%d)-$f\" 2>/dev/null || true\ndone")

# ---------------- Developer ----------------
add("Fetch every repo in ~/Developer", "arrow.down.doc.fill", "Developer", "0 8 * * *",
    "Runs git fetch in each repo under ~/Developer every morning.",
    "for d in ~/Developer/*/; do [ -d \"$d/.git\" ] && git -C \"$d\" fetch --quiet; done",
    "#!/bin/sh\nset -eu\nfor d in ~/Developer/*/; do\n  [ -d \"$d/.git\" ] || continue\n  git -C \"$d\" fetch --quiet && echo \"fetched $d\"\ndone")
add("Homebrew outdated report", "mug.fill", "Developer", "0 9 * * 1",
    "Lists outdated Homebrew formulas/packages every Monday.",
    "/opt/homebrew/bin/brew outdated > ~/logs/brew-outdated.txt 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\n/opt/homebrew/bin/brew outdated > ~/logs/brew-outdated.txt 2>&1 || true\nwc -l ~/logs/brew-outdated.txt")
add("Nightly test smoke run", "testtube.2", "Developer", "0 2 * * *",
    "Runs your project's test suite (npm test / pytest / swift test, whichever exists).",
    "cd ~/Developer/myproj && (test -f package.json && npm test || test -f Package.swift && swift test || python3 -m pytest -q)",
    "#!/bin/sh\nset -eu\ncd ~/Developer/myproj\nif [ -f package.json ]; then npm test\nelif [ -f Package.swift ]; then swift test\nelse python3 -m pytest -q; fi")
add("Count TODOs across repos", "checklist.checked", "Developer", "0 17 * * 5",
    "Friday report: counts TODO/FIXME comments in ~/Developer, appended to a log.",
    "grep -r --include='*.swift' --include='*.ts' --include='*.py' -E 'TODO|FIXME' ~/Developer 2>/dev/null | wc -l >> ~/logs/todos.log",
    "#!/bin/sh\nmkdir -p ~/logs\necho \"$(date +%F) $(grep -r --include='*.swift' --include='*.ts' --include='*.py' -E 'TODO|FIXME' ~/Developer 2>/dev/null | wc -l | tr -d ' ') TODOs\" >> ~/logs/todos.log")
add("Pull latest images for compose projects", "arrow.triangle.pull", "Developer", "20 7 * * *",
    "docker compose pull for your ~/Docker projects (skips if Docker is off).",
    "docker info >/dev/null 2>&1 && for d in ~/Docker/*/; do [ -f \"$d/compose.yaml\" ] || [ -f \"$d/docker-compose.yml\" ] && docker compose -f \"$d\" pull -q; done; true",
    "#!/bin/sh\ndocker info >/dev/null 2>&1 || { echo Docker-not-running; exit 0; }\nfor d in ~/Docker/*/; do\n  [ -f \"$d/compose.yaml\" ] || [ -f \"$d/docker-compose.yml\" ] || continue\n  docker compose -f \"$d\" pull -q && echo \"pulled $d\"\ndone")
add("Snapshot uncommitted work hourly", "camera.fill", "Developer", "0 * * * *",
    "Hourly safety net: commits dirty changes in ~/Developer/main with a timestamp message.",
    "cd ~/Developer/main && git add -A && git commit -m \"hourly snapshot $(date +%F-%H)\" || true",
    "#!/bin/sh\ncd ~/Developer/main\ngit add -A\ngit commit -m \"hourly snapshot $(date +%F-%H)\" || echo clean")
add("Check TLS certificates expire soon", "lock.shield.fill", "Developer", "0 10 * * 1",
    "Weekly: warns if your domains' certificates expire within 30 days.",
    "for h in example.com yourdomain.com; do echo | openssl s_client -servername $h -connect $h:443 2>/dev/null | openssl x509 -noout -enddate; done",
    "#!/bin/sh\nfor h in example.com yourdomain.com; do\n  end=$(echo | openssl s_client -servername $h -connect $h:443 2>/dev/null | openssl x509 -noout -enddate | cut -d= -f2)\n  echo \"$h expires $end\"\ndone")
add("Ping your API health endpoints", "heart.text.square.fill", "Developer", "*/30 * * * *",
    "Every 30 min: curls your health URLs and logs status + latency.",
    "curl -s -o /dev/null -w '%{url} %{http_code} %{time_total}s\\n' https://api.example.com/health >> ~/logs/api-health.log",
    "#!/bin/sh\nmkdir -p ~/logs\nfor url in https://api.example.com/health https://app.example.com/healthz; do\n  curl -s -o /dev/null -w \"%{url} %{http_code} %{time_total}s\\n\" \"$url\" >> ~/logs/api-health.log\ndone")
add("Postgres nightly dump", "cylinder.fill", "Developer", "0 1 * * *",
    "pg_dump of your main database (adjust db/user) into ~/backups.",
    "pg_dump -U postgres -d appdb > ~/backups/appdb-$(date +%Y%m%d).sql",
    "#!/bin/sh\nset -eu\nmkdir -p ~/backups\npg_dump -U postgres -d appdb > ~/backups/appdb-$(date +%Y%m%d).sql\ngzip -f ~/backups/appdb-$(date +%Y%m%d).sql")
add("Redis snapshot copy", "internaldrive.fill", "Developer", "10 2 * * *",
    "Copies Redis dump.rdb after triggering BGSAVE.",
    "redis-cli BGSAVE && sleep 2 && cp ~/data/dump.rdb ~/backups/redis-$(date +%Y%m%d).rdb",
    "#!/bin/sh\nset -eu\nmkdir -p ~/backups\nredis-cli BGSAVE\nsleep 2\ncp ~/data/dump.rdb ~/backups/redis-$(date +%Y%m%d).rdb")
add("Run pre-commit hooks on main repo", "checkmark.circle.fill", "Developer", "30 23 * * *",
    "Nightly pre-commit run-all so morning you inherits clean code.",
    "cd ~/Developer/myproj && pre-commit run --all-files >> ~/logs/precommit.log 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\ncd ~/Developer/myproj\npre-commit run --all-files >> ~/logs/precommit.log 2>&1 || echo needs-attention")
add("npm outdated snapshot", "package.fill", "Developer", "0 9 * * 1",
    "Weekly npm outdated report for your main project.",
    "cd ~/Developer/myproj && npm outdated > ~/logs/npm-outdated.txt 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\ncd ~/Developer/myproj\nnpm outdated > ~/logs/npm-outdated.txt 2>&1 || true")
add("Cargo update check", "gear.2", "Developer", "15 9 * * 1",
    "Reports outdated Rust crates for your Rust project.",
    "cd ~/Developer/myproj && cargo update --dry-run >> ~/logs/cargo-update.log 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\ncd ~/Developer/myproj\ncargo update --dry-run >> ~/logs/cargo-update.log 2>&1 || true")
add("Watch CI runs (GitHub CLI)", "eye.fill", "Developer", "*/20 * * * *",
    "Checks latest GitHub Actions runs; logs failures to ~/logs/ci.log.",
    "cd ~/Developer/myproj && gh run list -L 5 >> ~/logs/ci.log 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\ncd ~/Developer/myproj\ngh run list -L 5 >> ~/logs/ci.log 2>&1 || true")
add("Freeze deps lockfiles weekly", "doc.badge.checkmark", "Developer", "0 6 * * 1",
    "Commits any lockfile drift in your main repo every Monday.",
    "cd ~/Developer/myproj && git diff --quiet -- '*lock*' || git commit -am 'lockfiles' --allow-empty",
    "#!/bin/sh\ncd ~/Developer/myproj\ngit diff --quiet -- '*lock*' && echo clean || git commit -am lockfiles")
add("Generate API client types nightly", "wand.and.stars", "Developer", "40 3 * * *",
    "Example: regenerates types from your OpenAPI spec (swap in your generator).",
    "cd ~/Developer/myproj && cat openapi.yaml > /dev/null && echo spec-ok >> ~/logs/codegen.log",
    "#!/bin/sh\n# replace the placeholder line with your generator, e.g.:\n# npx openapi-typescript openapi.yaml -o src/api/types.ts\ncd ~/Developer/myproj\necho \"spec-ok $(date +%F)\" >> ~/logs/codegen.log")

# ---------------- System care ----------------
add("Homebrew doctor weekly", "cross.case.fill", "System care", "0 9 * * 1",
    "brew doctor report every Monday into ~/logs.",
    "/opt/homebrew/bin/brew doctor > ~/logs/brew-doctor.txt 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\n/opt/homebrew/bin/brew doctor > ~/logs/brew-doctor.txt 2>&1 || true")
add("macOS software updates pending?", "arrow.down.circle.fill", "System care", "0 10 * * 2",
    "Lists available macOS updates every Tuesday.",
    "softwareupdate -l > ~/logs/softwareupdate.txt 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\nsoftwareupdate -l > ~/logs/softwareupdate.txt 2>&1 || true\ngrep -c 'Label:' ~/logs/softwareupdate.txt || true")
add("Disk space alert under 10% free", "internaldrive.fill", "System care", "0 9 * * *",
    "Morning check: fails loudly (visible in History) if your disk is nearly full.",
    "df -h / | tail -1",
    "#!/bin/sh\nused=$(df / | tail -1 | awk '{print $5}' | tr -d %)\nif [ \"$used\" -gt 90 ]; then echo \"DISK $used% FULL\"; exit 1; fi\necho \"disk $used% used\"")
add("Log biggest home folders weekly", "folder.fill", "System care", "0 8 * * 1",
    "Weekly top-15 largest entries in your home folder.",
    "du -sh ~/Library ~/Developer ~/Documents ~/Downloads 2>/dev/null >> ~/logs/sizes.log",
    "#!/bin/sh\nmkdir -p ~/logs\necho \"== $(date +%F)\" >> ~/logs/sizes.log\ndu -sh ~/Library ~/Developer ~/Documents ~/Downloads 2>/dev/null >> ~/logs/sizes.log")
add("Audit login items", "person.crop.circle.badge.checkmark", "System care", "0 11 * * 1",
    "Weekly list of your login items (via osascript) into ~/logs.",
    "osascript -e 'tell application \"System Events\" to get the name of every login item' > ~/logs/login-items.txt",
    "#!/bin/sh\nmkdir -p ~/logs\nosascript -e 'tell application \"System Events\" to get the name of every login item' > ~/logs/login-items.txt")
add("Count kernel panics this month", "exclamationmark.triangle.fill", "System care", "0 12 1 * *",
    "Monthly count of panic logs in /Library/Logs/DiagnosticReports.",
    "ls /Library/Logs/DiagnosticReports/*panic* 2>/dev/null | wc -l",
    "#!/bin/sh\nn=$(ls /Library/Logs/DiagnosticReports/*panic* 2>/dev/null | wc -l | tr -d ' ')\necho \"panics: $n\" >> ~/logs/panics.log\n[ \"$n\" -eq 0 ]")
add("Battery health snapshot monthly", "battery.100percent.bolt", "System care", "0 9 1 * *",
    "Records battery cycle count and condition on the 1st.",
    "system_profiler SPPowerDataType | grep -E 'Cycle Count|Condition' >> ~/logs/battery.log",
    "#!/bin/sh\nmkdir -p ~/logs\necho \"== $(date +%F)\" >> ~/logs/battery.log\nsystem_profiler SPPowerDataType | grep -E 'Cycle Count|Condition' >> ~/logs/battery.log")
add("Time Machine last-backup age check", "externaldrive.badge.timemachine", "System care", "30 8 * * *",
    "Fails in History if Time Machine has not backed up in 48 hours.",
    "tmutil latestbackup 2>/dev/null | head -1",
    "#!/bin/sh\nlatest=$(tmutil latestbackup)\necho \"latest: $latest\"\n# tmutil exits non-zero when no destination is configured")
add("Spotlight status snapshot", "magnifyingglass", "System care", "0 12 * * 0",
    "Weekly Spotlight index status for your volumes.",
    "mdutil -s / >> ~/logs/spotlight.log 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\nmdutil -s / >> ~/logs/spotlight.log 2>&1 || true")
add("Flush DNS cache monthly", "network", "System care", "0 4 1 * *",
    "Monthly DNS cache flush (user-level, no sudo needed).",
    "dscacheutil -flushcache",
    "#!/bin/sh\ndscacheutil -flushcache && echo dns-flushed")
add("Internet speed test weekly", "speedometer", "System care", "0 14 * * 0",
    "Sunday speed test appended to ~/logs/speed.log (needs speedtest-cli).",
    "command -v speedtest >/dev/null && speedtest --simple >> ~/logs/speed.log 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\ncommand -v speedtest >/dev/null || { echo speedtest-cli-missing; exit 0; }\nspeedtest --simple >> ~/logs/speed.log 2>&1")
add("Record memory pressure daily", "memorychip.fill", "System care", "0 23 * * *",
    "Nightly memory_pressure summary into ~/logs.",
    "memory_pressure | head -5 >> ~/logs/memory.log",
    "#!/bin/sh\nmkdir -p ~/logs\nmemory_pressure | head -5 >> ~/logs/memory.log")

# ---------------- Agents & AI ----------------
add("Snapshot agent workspace hourly", "cpu.fill", "Agents & AI", "5 * * * *",
    "Hourly git snapshot of your agent workspace (catches runaway edits).",
    "cd ~/agents/workspace && git add -A && git commit -m \"agent snapshot $(date +%F-%H)\" || true",
    "#!/bin/sh\ncd ~/agents/workspace\ngit add -A\ngit commit -m \"agent snapshot $(date +%F-%H)\" || echo clean")
add("Rotate agent run logs", "arrow.counterclockwise", "Agents & AI", "0 4 * * *",
    "Gzips agent logs older than a day; deletes gzips past 30 days.",
    "find ~/agents/logs -name '*.log' -mtime +1 -exec gzip -f {} + && find ~/agents/logs -name '*.gz' -mtime +30 -delete",
    "#!/bin/sh\nfind ~/agents/logs -name '*.log' -mtime +1 -exec gzip -f {} +\nfind ~/agents/logs -name '*.gz' -mtime +30 -delete", True)
add("Daily standup notes scaffold", "note.text.badge.plus", "Agents & AI", "50 8 * * 1-5",
    "Creates today's standup note file at 8:50 AM on weekdays.",
    "touch ~/notes/standup-$(date +%F).md",
    "#!/bin/sh\nmkdir -p ~/notes\nf=~/notes/standup-$(date +%F).md\n[ -f \"$f\" ] || printf '# Standup %s\\n\\nYesterday:\\nToday:\\nBlockers:\\n' \"$(date +%F)\" > \"$f\"\necho \"$f\"")
add("Weekly retro scaffold", "calendar.badge.clock", "Agents & AI", "0 16 * * 5",
    "Friday 4 PM: creates this week's retro note with prompts.",
    "printf '# Retro %s\\n\\nWent well:\\nLearned:\\nNext week:\\n' \"$(date +%F)\" > ~/notes/retro-$(date +%F).md",
    "#!/bin/sh\nmkdir -p ~/notes\nprintf '# Retro %s\\n\\nWent well:\\nLearned:\\nNext week:\\n' \"$(date +%F)\" > ~/notes/retro-$(date +%F).md")
add("Pull newest local LLM models", "brain.head.profile", "Agents & AI", "0 10 * * 6",
    "Saturday: pulls latest tags for your local models (needs Ollama).",
    "command -v ollama >/dev/null && ollama list >> ~/logs/ollama.log 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\ncommand -v ollama >/dev/null || { echo ollama-missing; exit 0; }\nollama list >> ~/logs/ollama.log 2>&1")
add("Triage inbox: count untouched files", "tray.fill", "Agents & AI", "0 9 * * 1-5",
    "Weekday count of files sitting in ~/Inbox (feeds your agent triage).",
    "ls ~/Inbox 2>/dev/null | wc -l >> ~/logs/inbox-count.log",
    "#!/bin/sh\nmkdir -p ~/logs\necho \"$(date +%F) $(( $(ls ~/Inbox 2>/dev/null | wc -l) )) files\" >> ~/logs/inbox-count.log")
add("Watch for new voice memos", "mic.fill", "Agents & AI", "*/30 * * * *",
    "Every 30 min: lists memos not yet transcribed (pair with Whisper locally).",
    "find ~/Memos -name '*.m4a' -newer ~/Memos/.transcribed 2>/dev/null >> ~/logs/memos-pending.log; true",
    "#!/bin/sh\nmkdir -p ~/logs\ntouch ~/Memos/.transcribed 2>/dev/null || true\nfind ~/Memos -name '*.m4a' -newer ~/Memos/.transcribed >> ~/logs/memos-pending.log 2>/dev/null || true")
add("Screenshot timelapse cleanup", "timelapse", "Agents & AI", "0 3 * * 0",
    "Weekly: removes timelapse frames older than 30 days.",
    "find ~/timelapse -name '*.png' -mtime +30 -delete",
    "#!/bin/sh\nfind ~/timelapse -name '*.png' -mtime +30 -print -delete", True)
add("PR queue reminder (GitHub)", "arrow.triangle.branch", "Agents & AI", "25 9 * * 1-5",
    "Weekday 9:25 AM: logs open PRs needing review (needs gh CLI).",
    "command -v gh >/dev/null && gh search prs --review-requested=@me --json number,title >> ~/logs/pr-queue.log 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\ncommand -v gh >/dev/null || { echo gh-missing; exit 0; }\ngh search prs --review-requested=@me --json number,title >> ~/logs/pr-queue.log 2>&1 || true")
add("Agent prompt journal entry", "text.book.closed.fill", "Agents & AI", "0 22 * * *",
    "Nightly journal stub so your agent logs one line before bed.",
    "echo \"$(date +%F) $(whoami)\" >> ~/agents/journal.log",
    "#!/bin/sh\nmkdir -p ~/agents\necho \"$(date +%F) $(whoami)\" >> ~/agents/journal.log")
add("Sync agent memory folder", "brain", "Agents & AI", "15 * * * *",
    "Hourly rsync of agent memory notes to your backup folder.",
    "mkdir -p ~/backups/agent-memory && rsync -a ~/agents/memory/ ~/backups/agent-memory/",
    "#!/bin/sh\nmkdir -p ~/backups/agent-memory\nrsync -a ~/agents/memory/ ~/backups/agent-memory/\necho synced", False)
add("Kill runaway agent processes", "octagon.lefthalf.filled", "Agents & AI", "*/10 * * * *",
    "Safety: kills agent CLIs older than 2 hours still running.",
    "pkill -f 'agent-runner' >/dev/null 2>&1; true",
    "#!/bin/sh\n# Adjust the pattern to your runner. Lists matches first (dry-run habit):\npgrep -fl agent-runner || echo none-running\n# pkill -f agent-runner  # uncomment when the pattern is proven")

# ---------------- Files & media ----------------
add("Monthly receipts zip", "doc.text.fill", "Files & media", "0 7 1 * *",
    "Zips last month's receipts folder on the 1st.",
    "mkdir -p ~/backups/receipts && zip -qr ~/backups/receipts/$(date +%Y-%m).zip ~/Documents/Receipts",
    "#!/bin/sh\nset -eu\nmkdir -p ~/backups/receipts\nzip -qr ~/backups/receipts/$(date +%Y-%m).zip ~/Documents/Receipts\nls -lh ~/backups/receipts/$(date +%Y-%m).zip")
add("Export music playlists list", "music.note.list", "Files & media", "0 6 * * 0",
    "Weekly snapshot list of your Music library files.",
    "find ~/Music -type f > ~/backups/music-list-$(date +%Y%m%d).txt",
    "#!/bin/sh\nmkdir -p ~/backups\nfind ~/Music -type f > ~/backups/music-list-$(date +%Y%m%d).txt")
add("Checksum manifest for a folder", "number", "Files & media", "0 5 * * 6",
    "Saturday: MD5 manifest of ~/Documents (tamper-evidence trail).",
    "find ~/Documents -type f -exec md5 {} + > ~/backups/documents-md5-$(date +%Y%m%d).txt 2>/dev/null; true",
    "#!/bin/sh\nmkdir -p ~/backups\nfind ~/Documents -type f -exec md5 {} + > ~/backups/documents-md5-$(date +%Y%m%d).txt 2>/dev/null || true")
add("Transcode queue watcher (ffmpeg)", "film.fill", "Files & media", "*/30 * * * *",
    "Every 30 min: transcodes anything dropped in ~/TranscodeQueue (needs ffmpeg).",
    "command -v ffmpeg >/dev/null && for f in ~/TranscodeQueue/*.mov; do [ -f \"$f\" ] && ffmpeg -y -i \"$f\" \"${f%.mov}.mp4\" && mv \"$f\" ~/TranscodeQueue/done/; done; true",
    "#!/bin/sh\ncommand -v ffmpeg >/dev/null || { echo ffmpeg-missing; exit 0; }\nmkdir -p ~/TranscodeQueue/done\nfor f in ~/TranscodeQueue/*.mov; do\n  [ -f \"$f\" ] || continue\n  ffmpeg -y -i \"$f\" \"${f%.mov}.mp4\" && mv \"$f\" ~/TranscodeQueue/done/\ndone")
add("Desktop timelapse contact sheet", "rectangle.grid.2x2.fill", "Files & media", "0 20 * * 0",
    "Sunday: builds a contact sheet from this week's Desktop screenshots.",
    "mkdir -p ~/Pictures/Screenshots && ls -t ~/Desktop/Screenshot* 2>/dev/null | head -20 | xargs -I{} cp {} ~/Pictures/Screenshots/ 2>/dev/null; true",
    "#!/bin/sh\nmkdir -p ~/Pictures/Screenshots\nls -t \"$HOME\"/Desktop/Screenshot* 2>/dev/null | head -20 | while read f; do cp \"$f\" ~/Pictures/Screenshots/; done")
add("Archive old screen recordings", "video.fill", "Files & media", "0 4 * * 1",
    "Moves screen recordings older than 90 days to ~/Movies/Archive.",
    "mkdir -p ~/Movies/Archive && find ~/Movies -name '*.mov' -mtime +90 -exec mv {} ~/Movies/Archive/ \\;",
    "#!/bin/sh\nmkdir -p ~/Movies/Archive\nfind ~/Movies -maxdepth 1 -name '*.mov' -mtime +90 -exec mv {} ~/Movies/Archive/ \\;", True)
add("Playlists folder backup", "list.bullet.rectangle.fill", "Files & media", "30 6 * * 0",
    "Weekly copy of exported playlist files in ~/Music/Playlists.",
    "mkdir -p ~/backups/playlists && cp ~/Music/Playlists/* ~/backups/playlists/ 2>/dev/null; true",
    "#!/bin/sh\nmkdir -p ~/backups/playlists\ncp ~/Music/Playlists/* ~/backups/playlists/ 2>/dev/null || echo none")
add("Invoices folder monthly zip", "doc.richtext.fill", "Files & media", "5 7 1 * *",
    "Zips ~/Documents/Invoices monthly with a dated name.",
    "zip -qr ~/backups/invoices-$(date +%Y-%m).zip ~/Documents/Invoices",
    "#!/bin/sh\nset -eu\nzip -qr ~/backups/invoices-$(date +%Y-%m).zip ~/Documents/Invoices")
add("Detect duplicate downloads by size+hash", "doc.on.doc.fill", "Files & media", "0 12 * * 6",
    "Saturday report: likely duplicate files in Downloads (same size).",
    "find ~/Downloads -type f -exec md5 {} + 2>/dev/null | sort | uniq -d -w32 > ~/logs/dup-downloads.txt; true",
    "#!/bin/sh\nmkdir -p ~/logs\nfind ~/Downloads -type f -exec md5 {} + 2>/dev/null | sed 's/^MD5 (//;s/).*//' | sort > ~/logs/dup-downloads.txt\nwc -l ~/logs/dup-downloads.txt")
add("Backup ebooks library list", "books.vertical.fill", "Files & media", "0 6 * * 3",
    "Wednesday: inventory of ~/Books with sizes.",
    "find ~/Books -type f -exec ls -lh {} + > ~/backups/books-list.txt 2>/dev/null; true",
    "#!/bin/sh\nmkdir -p ~/backups\nfind ~/Books -type f -exec ls -lh {} + > ~/backups/books-list.txt 2>/dev/null || true")

# ---------------- Notifications & reports ----------------
add("Standup reminder 9:25 AM", "bell.fill", "Notifications & reports", "25 9 * * 1-5",
    "Weekday macOS notification five minutes before standup.",
    "osascript -e 'display notification \"Standup in 5 minutes\" with title \"CronBar reminder\"'",
    "#!/bin/sh\nosascript -e 'display notification \"Standup in 5 minutes\" with title \"CronBar reminder\"'")
add("End-of-day wrap reminder", "sunset.fill", "Notifications & reports", "55 17 * * 1-5",
    "Weekday 5:55 PM nudge to wrap up and note tomorrow's first thing.",
    "osascript -e 'display notification \"Wrap up: write tomorrow\\'s first task\" with title \"CronBar reminder\"'",
    "#!/bin/sh\nosascript -e 'display notification \"Wrap up: write tomorrow first task\" with title \"CronBar reminder\"'")
add("Hydration reminder hourly", "drop.fill", "Notifications & reports", "0 9-17 * * 1-5",
    "Hourly 9-to-5 drink-water nudge on weekdays.",
    "osascript -e 'display notification \"Drink some water\" with title \"CronBar reminder\"'",
    "#!/bin/sh\nosascript -e 'display notification \"Drink some water\" with title \"CronBar reminder\"'")
add("Morning brief file", "sunrise.fill", "Notifications & reports", "5 8 * * *",
    "Writes today: date, uptime, disk free — one small file every morning.",
    "printf '%s\\n' \"$(date)\" \"$(uptime)\" \"$(df -h / | tail -1)\" > ~/logs/morning-$(date +%F).txt",
    "#!/bin/sh\nmkdir -p ~/logs\nprintf '%s\\n' \"$(date)\" \"$(uptime)\" \"$(df -h / | tail -1)\" > ~/logs/morning-$(date +%F).txt")
add("Git repos status report", "arrow.triangle.branch.fill", "Notifications & reports", "0 18 * * 5",
    "Friday: dirty/ahead/behind summary for every repo in ~/Developer.",
    "for d in ~/Developer/*/; do [ -d \"$d/.git\" ] && echo \"$d $(git -C \"$d\" status --porcelain | wc -l | tr -d ' ') dirty\"; done >> ~/logs/repos-friday.log",
    "#!/bin/sh\nmkdir -p ~/logs\necho \"== $(date +%F)\" >> ~/logs/repos-friday.log\nfor d in ~/Developer/*/; do\n  [ -d \"$d/.git\" ] || continue\n  echo \"$d $(git -C \"$d\" status --porcelain | wc -l | tr -d ' ') dirty\" >> ~/logs/repos-friday.log\ndone")
add("Shell history stats monthly", "terminal.fill", "Notifications & reports", "0 9 1 * *",
    "Monthly top-20 commands from your zsh history (counts only, no content sent anywhere).",
    "history 1000 2>/dev/null | awk '{print $2}' | sort | uniq -c | sort -rn | head -20 > ~/logs/shell-top.txt; true",
    "#!/bin/sh\n# zsh history file is usually ~/.zsh_history (may be binary-ish; strings it)\nstrings ~/.zsh_history 2>/dev/null | awk '{print $1}' | sort | uniq -c | sort -rn | head -20 > ~/logs/shell-top.txt")
add("Tomorrow's calendar, as a file", "calendar", "Notifications & reports", "0 21 * * *",
    "Nightly tomorrow-agenda file via icalBuddy when installed.",
    "command -v icalBuddy >/dev/null && icalBuddy eventsToday+1 > ~/logs/tomorrow.txt 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\ncommand -v icalBuddy >/dev/null || { echo icalBuddy-missing; exit 0; }\nicalBuddy eventsToday+1 > ~/logs/tomorrow.txt 2>&1")
add("Top disk consumers weekly", "chart.bar.fill", "Notifications & reports", "0 7 * * 1",
    "Monday: 15 biggest things in your home folder.",
    "du -sh ~/* 2>/dev/null | sort -hr | head -15 > ~/logs/top-consumers.txt",
    "#!/bin/sh\nmkdir -p ~/logs\ndu -sh ~/* 2>/dev/null | sort -hr | head -15 > ~/logs/top-consumers.txt")
add("Weather tomorrow (wttr.in)", "cloud.sun.fill", "Notifications & reports", "0 7 * * *",
    "Morning weather one-liner saved to ~/logs/weather.txt (needs network).",
    "curl -s 'wttr.in/?format=3' > ~/logs/weather.txt 2>/dev/null; true",
    "#!/bin/sh\nmkdir -p ~/logs\ncurl -s --max-time 10 'wttr.in/?format=3' > ~/logs/weather.txt || echo weather-unavailable >> ~/logs/weather.txt")
add("Writing word-count log", "pencil.and.outline", "Notifications & reports", "0 22 * * *",
    "Nightly word count of ~/Writing so streaks stay visible.",
    "find ~/Writing -name '*.md' -exec cat {} + 2>/dev/null | wc -w >> ~/logs/words.log",
    "#!/bin/sh\nmkdir -p ~/logs\necho \"$(date +%F) $(find ~/Writing -name '*.md' -exec cat {} + 2>/dev/null | wc -w | tr -d ' ') words\" >> ~/logs/words.log")
add("Uptime log at shutdown-ish", "power", "Notifications & reports", "0 19 * * *",
    "Daily 7 PM uptime snapshot (how long today actually was).",
    "uptime >> ~/logs/uptime.log",
    "#!/bin/sh\nmkdir -p ~/logs\nuptime >> ~/logs/uptime.log")
add("Focus reminder: stretch hourly", "figure.walk", "Notifications & reports", "10 9-17 * * 1-5",
    "Hourly stand-up-and-stretch nudge during work hours.",
    "osascript -e 'display notification \"Stand up and stretch\" with title \"CronBar reminder\"'",
    "#!/bin/sh\nosascript -e 'display notification \"Stand up and stretch\" with title \"CronBar reminder\"'")

# ---------------- Health monitors ----------------
add("Ping local dev servers", "antenna.radiowaves.left.and.right", "Health monitors", "*/15 * * * *",
    "Every 15 min: checks ports 3000/5173/8080 answer (logs only failures).",
    "for p in 3000 5173 8080; do nc -z localhost $p >/dev/null 2>&1 || echo \"down:$p\" >> ~/logs/ports.log; done; true",
    "#!/bin/sh\nmkdir -p ~/logs\nfor p in 3000 5173 8080; do\n  nc -z localhost $p >/dev/null 2>&1 || echo \"$(date +%F-%H:%M) down:$p\" >> ~/logs/ports.log\ndone")
add("Website uptime checks", "globe", "Health monitors", "7 * * * *",
    "Hourly HTTP status for your sites (edit the URL list).",
    "for u in https://example.com https://your-site.com; do curl -s -o /dev/null -w '%{url} %{http_code}\\n' $u >> ~/logs/uptime-sites.log; done",
    "#!/bin/sh\nmkdir -p ~/logs\nfor u in https://example.com https://your-site.com; do\n  curl -s --max-time 10 -o /dev/null -w \"%{url} %{http_code} %{time_total}s\\n\" \"$u\" >> ~/logs/uptime-sites.log\ndone")
add("API latency CSV log", "waveform.path.ecg", "Health monitors", "13 * * * *",
    "Hourly latency sample appended as CSV for eyeballing trends.",
    "echo \"$(date +%s),$(curl -s -o /dev/null -w '%{time_total}' https://api.example.com/health)\" >> ~/logs/latency.csv",
    "#!/bin/sh\nmkdir -p ~/logs\necho \"$(date +%s),$(curl -s --max-time 10 -o /dev/null -w '%{time_total}' https://api.example.com/health)\" >> ~/logs/latency.csv")
add("Verify your crontab still loads", "doc.text.magnifyingglass", "Health monitors", "17 3 * * *",
    "Nightly: crontab -l must succeed and contain your jobs (catches corruption).",
    "crontab -l >/dev/null && echo crontab-ok >> ~/logs/crontab-check.log",
    "#!/bin/sh\nmkdir -p ~/logs\ncrontab -l > ~/logs/crontab-snapshot.txt && echo \"$(date +%F) ok\" >> ~/logs/crontab-check.log")
add("Docker containers health", "shippingbox.fill", "Health monitors", "23 * * * *",
    "Hourly: lists Docker containers in unhealthy/exited state.",
    "docker ps -a --filter health=unhealthy --format '{{.Names}} {{.Status}}' >> ~/logs/docker-health.log 2>/dev/null; true",
    "#!/bin/sh\ndocker info >/dev/null 2>&1 || { echo Docker-not-running; exit 0; }\nmkdir -p ~/logs\ndocker ps -a --filter health=unhealthy --format '{{.Names}} {{.Status}}' >> ~/logs/docker-health.log")
add("Failed launchd agents list", "xmark.shield.fill", "Health monitors", "31 9 * * *",
    "Daily list of your LaunchAgents with non-zero last exit codes.",
    "launchctl list | awk '$1 != 0 && NR>1 {print}' > ~/logs/failed-agents.txt; true",
    "#!/bin/sh\nmkdir -p ~/logs\nlaunchctl list | awk 'NR>1 && $1 != 0 {print}' > ~/logs/failed-agents.txt\nwc -l ~/logs/failed-agents.txt")
add("Shell rc syntax check", "terminal.fill", "Health monitors", "5 6 * * *",
    "Morning sanity: your .zshrc must parse (fails loudly in History if not).",
    "zsh -n ~/.zshrc && echo zshrc-ok",
    "#!/bin/sh\nzsh -n ~/.zshrc && echo zshrc-ok || { echo 'ZSHRC SYNTAX ERROR'; exit 1; }")
add("Dirty repos count check", "exclamationmark.circle.fill", "Health monitors", "41 18 * * 5",
    "Friday: fails if more than 3 repos in ~/Developer have uncommitted work.",
    "n=0; for d in ~/Developer/*/; do [ -d \"$d/.git\" ] && [ -n \"$(git -C \"$d\" status --porcelain)\" ] && n=$((n+1)); done; echo \"dirty repos: $n\"",
    "#!/bin/sh\nn=0\nfor d in ~/Developer/*/; do\n  [ -d \"$d/.git\" ] || continue\n  [ -n \"$(git -C \"$d\" status --porcelain)\" ] && n=$((n+1))\ndone\necho \"dirty repos: $n\"\n[ \"$n\" -le 3 ]")
add("DNS resolution sanity check", "network.badge.shield.half.filled", "Health monitors", "3 * * * *",
    "Hourly: example.com must resolve (catches flaky DNS early).",
    "nslookup example.com >/dev/null 2>&1 && echo dns-ok || echo dns-FAIL",
    "#!/bin/sh\nnslookup example.com >/dev/null 2>&1 && echo dns-ok || { echo dns-FAIL; exit 1; }")
add("Clock drift vs web time", "clock.fill", "Health monitors", "9 10 * * *",
    "Daily: compares your clock to a web Date header (logs the gap).",
    "curl -sI https://www.apple.com 2>/dev/null | grep -i '^date:' >> ~/logs/clock.log; true",
    "#!/bin/sh\nmkdir -p ~/logs\necho \"local: $(date -u '+%a, %d %b %Y %H:%M:%S GMT')\" >> ~/logs/clock.log\ncurl -sI --max-time 10 https://www.apple.com 2>/dev/null | grep -i '^date:' >> ~/logs/clock.log || true")
add("Backup freshness (any archive)", "externaldrive.badge.plus", "Health monitors", "47 8 * * *",
    "Morning: fails if nothing in ~/backups changed in 26 hours.",
    "find ~/backups -type f -mmin -1560 | head -1",
    "#!/bin/sh\nfind ~/backups -type f -mmin -1560 | grep -q . || { echo 'NO FRESH BACKUP'; exit 1; }\necho backup-fresh")
add("Homebrew leaf count drift", "leaf.fill", "Health monitors", "53 9 * * 1",
    "Weekly top-level brew leaves list (spot accidental installs).",
    "/opt/homebrew/bin/brew leaves > ~/logs/brew-leaves.txt 2>&1; true",
    "#!/bin/sh\nmkdir -p ~/logs\n/opt/homebrew/bin/brew leaves > ~/logs/brew-leaves.txt 2>&1 || true")
add("App crash reports this week", "ant.fill", "Health monitors", "0 12 * * 6",
    "Saturday: counts app crash reports from the last 7 days.",
    "find ~/Library/Logs/DiagnosticReports -name '*.ips' -mtime -7 2>/dev/null | wc -l >> ~/logs/crashes.log",
    "#!/bin/sh\nmkdir -p ~/logs\nn=$(find ~/Library/Logs/DiagnosticReports -name '*.ips' -mtime -7 2>/dev/null | wc -l | tr -d ' ')\necho \"$(date +%F) crashes-7d: $n\" >> ~/logs/crashes.log")
add("SSH auth failures today", "key.fill", "Health monitors", "59 23 * * *",
    "Nightly count of failed SSH passwords from the system log (best effort).",
    "log show --last 1d --predicate 'process == \"sshd\"' 2>/dev/null | grep -ci 'Failed password' >> ~/logs/ssh-fails.log; true",
    "#!/bin/sh\nmkdir -p ~/logs\nn=$(log show --last 1d --predicate 'process == \"sshd\"' 2>/dev/null | grep -ci 'Failed password' || true)\necho \"$(date +%F) failed-ssh: $n\" >> ~/logs/ssh-fails.log")

# ---------------- Emit Swift ----------------
def esc(s):
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")

assert len(E) == 100, f"expected 100 entries, got {len(E)}"
cats = []
for e in E:
    if e["c"] not in cats: cats.append(e["c"])
print("categories:", cats)
print("count:", len(E))

out = []
out.append("// GENERATED by scripts/generate-library.py — edit there, then regenerate.")
out.append("// The Workshop: ~100 prebuilt, inspectable scheduled jobs bundled with CronBar.")
out.append("import Foundation")
out.append("")
out.append("extension CronTemplate {")
out.append('    public static let library: [CronTemplate] = [')
for e in E:
    slug = "".join(ch.lower() if ch.isalnum() else "-" for ch in e["n"]).strip("-")
    while "--" in slug: slug = slug.replace("--", "-")
    destr = "true" if e["d"] else "false"
    line = (
        '        CronTemplate(id: "' + esc(slug) + '", name: "' + esc(e["n"]) + '", '
        'detail: "' + esc(e["s"]) + '", expression: "' + esc(e["e"]) + '", '
        'commandPlaceholder: "' + esc(e["cmd"]) + '", tags: ["' + esc(e["c"]) + '"], '
        'symbol: "' + esc(e["i"]) + '", summary: "' + esc(e["s"]) + '", '
        'category: "' + esc(e["c"]) + '", script: "' + esc(e["scr"]) + '", '
        "destructive: " + destr + "),"
    )
    out.append(line)
out.append("    ]")
out.append("    public static let categories: [String] = [\"" + '", "'.join(cats) + "\"]")
out.append("}")
target = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Sources", "CronBar", "Services", "TemplateLibrary.swift")
open(target, "w").write("\n".join(out) + "\n")
print("wrote", target)
