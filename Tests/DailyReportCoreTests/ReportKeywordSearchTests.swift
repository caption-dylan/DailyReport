import Testing
@testable import DailyReportCore

private let history: [String: Report] = [
    "2026-11-28": Report(date: "2026-11-28", groups: [
        .init(id: "new-work", projectID: "p", name: "Coinity", section: .work, text: "修复登录\nAPI timeout"),
        .init(id: "new-plan", projectID: "p", name: "Coinity", section: .plan, text: "检查 API 日志")
    ]),
    "2025-10-09": Report(date: "2025-10-09", groups: [
        .init(id: "old", projectID: "p", name: "OldCoinity", section: .work, text: "处理登录问题\n无关内容\n100% [完成]"),
        .init(id: "empty", projectID: "q", name: "Coinity", section: .work, text: "  ")
    ])
]

@Test func reportKeywordSearchAcrossMonthsAndSections() {
    let names = ReportKeywordSearch.search(reports: history, query: "  COINITY  ")
    #expect(names.map(\.groupID) == ["new-work", "new-plan", "old"])
    let body = ReportKeywordSearch.search(reports: history, query: "登录")
    #expect(body.map(\.date) == ["2026-11-28", "2025-10-09"])
    #expect(body.map(\.excerpt) == ["修复登录", "处理登录问题"])
    let plans = ReportKeywordSearch.search(reports: history, query: "api")
    #expect(plans.map(\.section) == [.work, .plan])
    #expect(ReportKeywordSearch.search(reports: history, query: "2025-10").map(\.groupID) == ["old"])
}

@Test func reportKeywordSearchTreatsQueryLiterally() {
    #expect(ReportKeywordSearch.search(reports: history, query: "  \n").isEmpty)
    #expect(ReportKeywordSearch.search(reports: history, query: "missing").isEmpty)
    #expect(ReportKeywordSearch.search(reports: history, query: "[完成]").first?.groupID == "old")
    #expect(ReportKeywordSearch.search(reports: history, query: "%").first?.groupID == "old")
}
