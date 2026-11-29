import Testing
@testable import DailyReportCore

@Test func managementHiddenProjectsAlwaysLast() {
    let projects = [
        Project(id: "hidden-a", name: "Alpha", active: false, count: 99),
        Project(id: "shown-z", name: "Zulu", count: 5),
        Project(id: "hidden-b", name: "Beta", active: false, count: 100),
        Project(id: "shown-a", name: "Able", count: 1)
    ]
    #expect(ProjectManagementOrder.rows(projects).map(\.id) == ["shown-z", "shown-a", "hidden-b", "hidden-a"])
    #expect(ProjectManagementOrder.rows(projects, byUsage: false).map(\.id) == ["shown-a", "shown-z", "hidden-a", "hidden-b"])
    #expect(ProjectManagementOrder.rows(projects, search: "a", byUsage: false).map(\.id) == ["shown-a", "hidden-a", "hidden-b"])
}

@Test func managementVisibilityChangesReorderImmediately() {
    var projects = [
        Project(id: "a", name: "A", count: 10),
        Project(id: "b", name: "B", active: false, count: 30)
    ]
    #expect(ProjectManagementOrder.rows(projects).map(\.id) == ["a", "b"])
    projects[1].active = true
    #expect(ProjectManagementOrder.rows(projects).map(\.id) == ["b", "a"])
    projects[1].active = false
    #expect(ProjectManagementOrder.rows(projects).map(\.id) == ["a", "b"])
}
