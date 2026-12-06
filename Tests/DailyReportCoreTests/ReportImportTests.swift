import XCTest
@testable import DailyReportCore

final class ReportImportTests: XCTestCase {
    func testSevenCalendarDays() {
        XCTAssertTrue(LocalDay.editable("2026-11-30", today: "2026-11-30"))
        XCTAssertTrue(LocalDay.editable("2026-11-24", today: "2026-11-30"))
        XCTAssertFalse(LocalDay.editable("2026-11-23", today: "2026-11-30"))
        XCTAssertFalse(LocalDay.editable("2026-12-01", today: "2026-11-30"))
        XCTAssertTrue(LocalDay.editable("2026-12-27", today: "2027-01-02"))
        XCTAssertFalse(LocalDay.editable("2026-12-26", today: "2027-01-02"))
        XCTAssertFalse(LocalDay.editable("2026-02-30", today: "2026-03-02"))
    }

    func testRoundTripAndAppendWithoutDuplicates() throws {
        let raw = """
        2026-11-27
        [Baf2]
        1、处理线上问题
        2、测试接口

        明日计划：
        [Baf2]
        1、跟进问题
        """
        let parsed = try ReportImporter.parse(raw, defaultSection: .plan)
        XCTAssertEqual(parsed.sourceDate, "2026-11-27")
        XCTAssertEqual(parsed.groups.map(\.section), [.work, .plan])
        let p = Project(name: "Baf2")
        let projects = ["baf2": p]
        let report = ReportImporter.merge(parsed.groups, into: Report(date: "2026-11-27"), resolvedProjects: projects)
        XCTAssertEqual(ReportTextFormatter.format(report), raw)
        XCTAssertEqual(ReportImporter.merge(parsed.groups, into: report, resolvedProjects: projects), report)

        let extra = try ReportImporter.parse("[baf2]\n测试接口\n修复故障")
        let updated = ReportImporter.merge(extra.groups, into: report, resolvedProjects: projects)
        XCTAssertEqual(updated.groups[0].items, ["处理线上问题", "测试接口", "修复故障"])
        XCTAssertEqual(updated.groups[1], report.groups[1])
    }

    func testDefaultSectionAndInvalidInput() throws {
        let parsed = try ReportImporter.parse("[ Baf2 ]\r\n1. 测试", defaultSection: .plan)
        XCTAssertEqual(parsed.groups.first?.name, "Baf2")
        XCTAssertEqual(parsed.groups.first?.section, .plan)
        XCTAssertThrowsError(try ReportImporter.parse("没有项目名称\n1、记录"))
        XCTAssertThrowsError(try ReportImporter.parse("[Baf2]\n\n"))
    }

    func testImportedTabsNormalizeBeforeMerge() throws {
        let parsed = try ReportImporter.parse("\t[Baf2]\r\n\t1、\t修复\t接口\r\n\t2、\t测试")
        XCTAssertEqual(parsed.groups.first?.lines, [" 1、 修复 接口", " 2、 测试"])
        let p = Project(name: "Baf2")
        let report = ReportImporter.merge(parsed.groups, into: Report(date: "2026-12-06"), resolvedProjects: ["baf2": p])
        XCTAssertEqual(report.groups.first?.text, " 1、 修复 接口\n 2、 测试")
        XCTAssertEqual(report.groups.first?.items, ["修复 接口", "测试"])
        let duplicate = try ReportImporter.parse("[Baf2]\n修复 接口")
        XCTAssertEqual(ReportImporter.merge(duplicate.groups, into: report, resolvedProjects: ["baf2": p]), report)
    }

    func testClearPersistsAndUpdatesUsage() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        defer {
            for suffix in ["", "-wal", "-shm"] {
                try? FileManager.default.removeItem(atPath: url.path + suffix)
            }
        }
        let db = try DatabaseManager(url: url)
        let project = try await db.createProject("Baf2")
        let group = ReportGroup(projectID: project.id, name: project.name, section: .work, text: "测试")
        try await db.save(Report(date: "2026-11-26", groups: [group]))
        try await db.save(Report(date: "2026-11-27", groups: [
            ReportGroup(projectID: project.id, name: project.name, section: .work, text: "处理")
        ]))
        try await db.save(Report(date: "2026-11-27"))
        let cleared = try await db.report("2026-11-27")
        let other = try await db.report("2026-11-26")
        let projects = try await db.projects()
        XCTAssertTrue(cleared.groups.isEmpty)
        XCTAssertEqual(other.groups.count, 1)
        XCTAssertEqual(projects.first?.count, 1)
        XCTAssertEqual(projects.first?.last, "2026-11-26")
    }
}
