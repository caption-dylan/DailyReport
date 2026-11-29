import Foundation
import Testing
@testable import DailyReportCore

@Test func batchImportPreservesProjectsAndDeduplicates() async throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
    defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) } }
    let db = try DatabaseManager(url: url)
    var existing = try await db.createProject("Baf2")
    existing.alias = "Baf"
    try await db.updateProject(existing)
    try await db.deleteProject(existing.id)
    let draft = Report(date: "2026-11-27", groups: [ReportGroup(projectID: existing.id, name: "旧名称", section: .work, text: "原记录")])
    try await db.save(draft)
    let parsed = try ReportImporter.parse("[Baf]\n原记录\n新增记录\n[baf2]\n新增记录\n[New]\n测试\n明日计划：\n[new]\n计划")
    let result = try await db.importReport(parsed, into: draft)
    #expect(result.saved.groups.count == 3)
    #expect(result.saved.groups.first?.name == "旧名称")
    #expect(result.saved.groups.first?.items == ["原记录", "新增记录"])
    #expect(result.projects.count == 2)
    #expect(result.projects.first(where: { $0.id == existing.id })?.active == true)
    #expect(result.projects.first(where: { $0.name == "New" })?.count == 2)
    let persisted = try await db.report(draft.date)
    #expect(persisted == result.saved)
    let repeated = try await db.importReport(parsed, into: result.draft)
    #expect(repeated.draft == result.draft)
    #expect(repeated.saved == result.saved)
}

@Test func failedBatchImportRollsBackNewProjects() async throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
    defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) } }
    let db = try DatabaseManager(url: url)
    let draft = Report(date: "2026-11-27", groups: [ReportGroup(projectID: "missing", name: "Invalid", section: .work, text: "记录")])
    let parsed = try ReportImporter.parse("[New]\n测试")
    do {
        _ = try await db.importReport(parsed, into: draft)
        Issue.record("Expected foreign key constraint failure")
    } catch {}
    let projects = try await db.projects()
    let saved = try await db.report(draft.date)
    #expect(projects.isEmpty)
    #expect(saved.groups.isEmpty)
}
