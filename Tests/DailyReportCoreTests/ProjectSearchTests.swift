import Testing
@testable import DailyReportCore

@Test func exactCoinityNameWinsOverKuznoDirectory() {
    let kuzno = Project(id: "kuzno", name: "Kuzno", directory: "/Projects/Coinity", count: 100)
    let coinity = Project(id: "coinity", name: "Coinity", count: 1)
    let index = ProjectSearchIndex(projects: [kuzno, coinity])
    for query in ["Coinity", "coinity", "[Coinity]", " Coinity "] {
        let result = index.search(query)
        #expect(result.projects.map(\.id) == ["coinity"])
        #expect(result.createName == nil)
    }
}

@Test func aliasesAndFuzzySearchKeepProjectIdentity() {
    let project = Project(id: "coinity", name: "Coinity", alias: "Coin")
    let kuzno = Project(id: "kuzno", name: "Kuzno")
    let index = ProjectSearchIndex(projects: [kuzno, project])
    #expect(index.search("Coin").projects.map(\.id) == ["coinity"])
    #expect(index.search("Coin").createName == nil)
    #expect(index.search("cnt").projects.map(\.id) == ["coinity"])
    #expect(index.search("Kuzno").projects.map(\.id) == ["kuzno"])
    #expect(index.search("Coinity").projects.map(\.id) == ["coinity"])
}

@Test func searchCatalogRefreshAndInactiveFiltering() {
    let old = Project(id: "kuzno", name: "Kuzno")
    let new = Project(id: "coinity", name: "Coinity")
    let inactive = Project(id: "hidden", name: "Hidden", active: false)
    #expect(ProjectSearchIndex(projects: [old]).search("Coinity").projects.isEmpty)
    let updated = ProjectSearchIndex(projects: [old, new, inactive])
    #expect(updated.search("Coinity").projects.map(\.id) == ["coinity"])
    #expect(updated.search("").projects.map(\.id) == ["kuzno", "coinity"])
    #expect(updated.search("Hidden").projects.isEmpty)
}
