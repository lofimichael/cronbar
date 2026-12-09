import XCTest
@testable import CronBar

final class CronScheduleTests: XCTestCase {
    func testMacros() {
        XCTAssertEqual(CronSchedule.parse("@daily")?.expression, "@daily")
        XCTAssertEqual(CronSchedule.parse("@hourly")?.expression, "@hourly")
        XCTAssertTrue(CronSchedule.parse("@reboot")!.isReboot)
        XCTAssertEqual(CronSchedule.parse("@weekly")?.dayOfWeek.values, [0])
    }

    func testFields() {
        let s = CronSchedule.parse("*/15 9-17 * * 1-5")!
        XCTAssertEqual(s.minute.values, [0, 15, 30, 45])
        XCTAssertEqual(s.hour.values.count, 9)
        XCTAssertEqual(s.dayOfWeek.values, [1, 2, 3, 4, 5])
        XCTAssertEqual(s.expression, "*/15 9-17 * * 1-5")
    }

    func testNames() {
        let s = CronSchedule.parse("0 9 * jan mon")!
        XCTAssertEqual(s.month.values, [1])
        XCTAssertEqual(s.dayOfWeek.values, [1])
        let s2 = CronSchedule.parse("0 0 * * sun")!
        XCTAssertEqual(s2.dayOfWeek.values, [0])
        let s7 = CronSchedule.parse("0 0 * * 7")!
        XCTAssertEqual(s7.dayOfWeek.values, [0])
    }

    func testInvalid() {
        XCTAssertNil(CronSchedule.parse("61 * * * *"))
        XCTAssertNil(CronSchedule.parse("* * * *"))
        XCTAssertNil(CronSchedule.parse("0 25 * * *"))
        XCTAssertNil(CronSchedule.parse("bogus"))
    }

    func testNextRunsDaily() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let s = CronSchedule.parse("0 2 * * *")!
        var comps = DateComponents(); comps.year = 2026; comps.month = 1; comps.day = 1; comps.hour = 3
        let after = cal.date(from: comps)!
        let next = s.nextRun(after: after, calendar: cal)!
        let nc = cal.dateComponents([.day, .hour, .minute], from: next)
        XCTAssertEqual(nc.day, 2); XCTAssertEqual(nc.hour, 2); XCTAssertEqual(nc.minute, 0)
    }

    func testNextRunsWeekday() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let s = CronSchedule.parse("30 8 * * 1-5")!
        // 2026-01-02 is a Friday. After Fri 9am -> Mon Jan 5 8:30.
        var comps = DateComponents(); comps.year = 2026; comps.month = 1; comps.day = 2; comps.hour = 9
        let after = cal.date(from: comps)!
        let next = s.nextRun(after: after, calendar: cal)!
        let nc = cal.dateComponents([.day, .hour, .minute, .weekday], from: next)
        XCTAssertEqual(nc.day, 5); XCTAssertEqual(nc.hour, 8); XCTAssertEqual(nc.minute, 30)
    }

    func testFeb29() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let s = CronSchedule.parse("0 0 29 2 *")!
        var comps = DateComponents(); comps.year = 2025; comps.month = 3; comps.day = 1
        let after = cal.date(from: comps)!
        let next = s.nextRun(after: after, calendar: cal)!
        let nc = cal.dateComponents([.year, .month, .day], from: next)
        XCTAssertEqual(nc.year, 2028); XCTAssertEqual(nc.month, 2); XCTAssertEqual(nc.day, 29)
    }

    func testImpossibleNever() {
        let s = CronSchedule.parse("0 0 31 2 *")!
        XCTAssertNil(s.nextRun(after: Date()))
    }

    func testDomDowOrRule() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        // dom=15 OR dow=Monday: Jan 2026 Mondays are 5,12,19,26; 15th is Thu.
        let s = CronSchedule.parse("0 9 15 * 1")!
        var comps = DateComponents(); comps.year = 2026; comps.month = 1; comps.day = 1; comps.hour = 10
        let after = cal.date(from: comps)!
        let first = s.nextRun(after: after, calendar: cal)!
        XCTAssertEqual(cal.component(.day, from: first), 5) // Monday, via dow
    }

    func testDrag() {
        let s = CronSchedule.parse("0 9 * * 1-5")!
        let dragged = s.dragged(toHour: 14, minute: 30, weekdayDelta: 0)
        XCTAssertEqual(dragged.expression, "30 14 * * 1-5")
        let shifted = s.dragged(toHour: 9, minute: 0, weekdayDelta: 2)
        XCTAssertEqual(shifted.dayOfWeek.values, [3, 4, 5, 6, 0])
    }

    func testHumanDescription() {
        XCTAssertTrue(CronSchedule.parse("0 9 * * 1-5")!.humanDescription.contains("weekdays"))
        XCTAssertTrue(CronSchedule.parse("@daily")!.humanDescription.contains("Every day"))
    }

    func testPreviousRun() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let s = CronSchedule.parse("0 2 * * *")!
        var comps = DateComponents(); comps.year = 2026; comps.month = 1; comps.day = 10; comps.hour = 1
        let before = cal.date(from: comps)!
        let prev = s.previousRun(before: before, calendar: cal)!
        XCTAssertEqual(cal.component(.day, from: prev), 9)
    }
}

final class CrontabDocumentTests: XCTestCase {
    func testRoundTrip() {
        let text = """
        # My jobs
        PATH=/usr/bin:/bin

        # Daily backup
        0 2 * * * /usr/local/bin/backup.sh
        # 30 8 * * 1-5 /usr/local/bin/brief.sh
        @reboot /usr/local/bin/start.sh >> ~/logs/start.log 2>&1

        """
        let doc = CrontabDocument.parse(text)
        XCTAssertEqual(doc.jobs.count, 3)
        XCTAssertEqual(doc.jobs[0].name, "Daily backup")
        XCTAssertFalse(doc.jobs[1].isEnabled)
        XCTAssertTrue(doc.jobs[2].schedule.isReboot)
        XCTAssertEqual(doc.jobs[2].outputFile, "~/logs/start.log")
        XCTAssertEqual(doc.environments.first?.name, "PATH")
        let rendered = doc.renderedText
        XCTAssertTrue(rendered.contains("0 2 * * * /usr/local/bin/backup.sh"))
        XCTAssertTrue(rendered.contains("# 30 8 * * 1-5 /usr/local/bin/brief.sh"))
        XCTAssertTrue(rendered.contains("@reboot /usr/local/bin/start.sh"))
    }

    func testTagsMetadata() {
        let text = "# cronbar:tags backup, daily\n0 2 * * * /bin/true\n"
        let doc = CrontabDocument.parse(text)
        XCTAssertEqual(doc.jobs.first?.tags, ["backup", "daily"])
        XCTAssertTrue(doc.renderedText.contains("# cronbar:tags backup, daily"))
    }

    func testHealthDuplicatesAndDead() {
        let text = """
        0 2 * * * /usr/local/bin/backup.sh
        0 2 * * * /usr/local/bin/backup.sh
        0 9 * * * /nonexistent/definitely-missing-binary-xyz

        """
        let issues = HealthChecker.check(document: CrontabDocument.parse(text))
        XCTAssertTrue(issues.contains { $0.title == "Duplicate job" })
        XCTAssertTrue(issues.contains { $0.title == "Command not found" })
    }
}

final class NaturalLanguageTests: XCTestCase {
    func testDailyAt2am() {
        let p = NaturalLanguage.parse("backup every day at 2am")!
        XCTAssertEqual(p.schedule.expression, "0 2 * * *")
        XCTAssertEqual(p.command, "backup")
    }

    func testWeekdays() {
        let p = NaturalLanguage.parse("weekdays at 9:30am standup ping")!
        XCTAssertEqual(p.schedule.expression, "30 9 * * 1-5")
        XCTAssertTrue(p.command.contains("standup"))
    }

    func testEvery15() {
        let p = NaturalLanguage.parse("every 15 min check mail")!
        XCTAssertEqual(p.schedule.expression, "*/15 * * * *")
        XCTAssertTrue(p.command.contains("check"))
    }

    func testMonday() {
        let p = NaturalLanguage.parse("every monday at 3pm cleanup")!
        XCTAssertEqual(p.schedule.expression, "0 15 * * 1")
    }

    func testReboot() {
        let p = NaturalLanguage.parse("at startup start agents")!
        XCTAssertTrue(p.schedule.isReboot)
    }
}

final class SingleModeTests: XCTestCase {
    /// CronBar is single-mode (Simple experience) since the attention-economy pass:
    /// the sidebar is one fixed plain-English set, and a legacy Pro preference
    /// must never resurrect the dense Pro UI.
    func testSidebarViewsAreTheSingleSimpleSet() {
        XCTAssertEqual(CronView.sidebarViews, [.jobs, .calendar, .history, .health, .templates, .backups])
        XCTAssertFalse(CronView.sidebarViews.contains(.launchAgents))
        XCTAssertEqual(CronView.jobs.label, "Scheduled Jobs")
        XCTAssertEqual(CronView.health.label, "Needs attention")
        XCTAssertEqual(CronView.templates.label, "Workshop")
    }

    @MainActor
    func testStoreDefaultsToSimpleExperience() {
        let defaults = UserDefaults.standard
        defaults.set("pro", forKey: "interfaceMode") // legacy pre-cut preference
        defer { defaults.removeObject(forKey: "interfaceMode") }
        let store = CronStore()
        XCTAssertTrue(store.isSimple)
        XCTAssertEqual(store.view, .jobs)
    }
}

final class WorkshopLibraryTests: XCTestCase {
    func testLibraryHas100InspectableJobs() {
        XCTAssertEqual(CronTemplate.library.count, 100)
        XCTAssertEqual(Set(CronTemplate.library.map(\.id)).count, 100)
        for t in CronTemplate.library {
            XCTAssertNotNil(CronSchedule.parse(t.expression), "unparseable expression in \(t.id)")
            XCTAssertFalse(t.commandPlaceholder.isEmpty, "empty command in \(t.id)")
            XCTAssertFalse(t.script.isEmpty, "missing inspectable script in \(t.id)")
            XCTAssertFalse(t.symbol.isEmpty, "missing icon in \(t.id)")
            XCTAssertFalse(t.category.isEmpty, "missing category in \(t.id)")
        }
    }
    func testLibraryCategories() {
        XCTAssertEqual(CronTemplate.categories.count, 8)
        for c in CronTemplate.categories {
            XCTAssertGreaterThan(CronTemplate.library.filter { $0.category == c }.count, 0)
        }
    }
}

final class UpcomingDedupeTests: XCTestCase {
    @MainActor
    func testUpcomingHasUniqueJobNames() {
        let store = CronStore()
        let names = store.upcoming.map(\.job.name)
        XCTAssertEqual(Set(names).count, names.count, "upcoming rail must not repeat a job name: \(names)")
    }
}
