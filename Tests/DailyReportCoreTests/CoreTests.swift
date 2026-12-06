import Foundation
import Testing
@testable import DailyReportCore

@Test func normalization() { #expect(ProjectNameNormalizer.clean(" [Baf2] ")=="Baf2"); #expect(ProjectNameNormalizer.clean("[]")==nil); #expect(ProjectNameNormalizer.clean("abc\ndef")==nil); #expect(ProjectNameNormalizer.key("BAF2")==ProjectNameNormalizer.key("Baf2")) }
@Test func exactFormat() {
    let report=Report(date:"2026-11-27",groups:[
        .init(projectID:"1",name:"QUANTVELO R2",section:.work,text:"发送成功了，但是填写进去显示验证码出错\n客户充钱没有上分啊"),
        .init(projectID:"2",name:"Kuzno",section:.work,text:"我们V1每天有多少返佣，能查到具体金额吗？"),
        .init(projectID:"3",name:"DEAI",section:.work,text:"看下线上授权了，怎么还是提示没有权限"),
        .init(projectID:"4",name:"FunStep",section:.work,text:"测试对接处理"),
        .init(projectID:"5",name:"Baf",section:.work,text:"慢查询处理"),
        .init(projectID:"6",name:"其它",section:.plan,text:"禅道问题处")])
    let expected="""
    2026-11-27
    [QUANTVELO R2]
    1、发送成功了，但是填写进去显示验证码出错
    2、客户充钱没有上分啊

    [Kuzno]
    1、我们V1每天有多少返佣，能查到具体金额吗？

    [DEAI]
    1、看下线上授权了，怎么还是提示没有权限

    [FunStep]
    1、测试对接处理

    [Baf]
    1、慢查询处理

    明日计划：
    [其它]
    1、禅道问题处
    """
    #expect(ReportTextFormatter.format(report)==expected)
    #expect(ReportTextFormatter.format(Report(date:"2026-11-27",groups:[.init(projectID:"a",name:"Baf2",section:.work,text:"1、处理线上问题\r\n\n2. 测试")]))=="2026-11-27\n[Baf2]\n1、处理线上问题\n2、测试")
}
@Test func persistenceUsageAndBackup() async throws {
    let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString);defer{try? FileManager.default.removeItem(at:folder)}
    let url=folder.appendingPathComponent("db.sqlite"), db=try DatabaseManager(url:url)
    let p=try await db.createProject("[Baf2]"), same=try await db.createProject("baf2")
    #expect(p.id==same.id); #expect(p.count==0)
    let scanned=try await db.createProject("Baf2",directory:"/Projects/Baf2");#expect(scanned.id==p.id)
    let report=Report(date:"2026-11-27",groups:[.init(projectID:p.id,name:p.name,section:.work,text:"任务1\n任务2"),.init(projectID:p.id,name:p.name,section:.plan,text:"计划")]);try await db.save(report)
    #expect(try await db.projects().first?.count==2);#expect(try await db.report(report.date)==report)
    var renamed=scanned;renamed.name="Baf New";try await db.updateProject(renamed);#expect(try await db.report(report.date).groups.first?.name=="Baf2")
    try await db.deleteProject(p.id);#expect(try await db.projects().first?.active==false)
    let backup=folder.appendingPathComponent("backup.sqlite");try await db.backup(to:backup);try await db.save(Report(date:report.date));#expect(try await db.projects().first?.count==0);#expect(try await db.reports().isEmpty)
    try await db.restore(from:backup);#expect(try await db.report(report.date)==report)
    let reopened=try DatabaseManager(url:url);#expect(try await reopened.report(report.date)==report)
}
@Test func emptyAndSorting() async throws { let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString);defer{try? FileManager.default.removeItem(at:url)};let db=try DatabaseManager(url:url.appendingPathComponent("db.sqlite"));let a=try await db.createProject("A"),b=try await db.createProject("B");try await db.save(Report(date:"2026-11-27",groups:[.init(projectID:a.id,name:a.name,section:.work,text:"   ")]));#expect(try await db.reports().isEmpty);try await db.save(Report(date:"2026-11-28",groups:[.init(projectID:b.id,name:b.name,section:.work,text:"任务") ]));#expect(try await db.projects().first?.id==b.id) }

@Test func pastedTabsPreserveContentAndLineBreaks() {
    let raw = "\t1、\t修复接口\t异常\r\n\t2.\t测试\t通过\n\t\t\n保留  空格"
    let normalized = " 1、 修复接口 异常\r\n 2. 测试 通过\n  \n保留  空格"
    #expect(ReportTextFormatter.normalizeTabs(raw) == normalized)
    #expect(ReportTextFormatter.normalizeTabs(normalized) == normalized)
    #expect(raw.utf16.count == normalized.utf16.count)
    #expect(ReportTextFormatter.normalizeTabs("emoji🙂\\t") == "emoji🙂\\t")
    #expect(ReportTextFormatter.items(raw) == ["修复接口 异常", "测试 通过", "保留  空格"])
    let report = Report(date: "2026-12-06", groups: [.init(projectID: "a", name: "Baf2", section: .work, text: raw)])
    #expect(ReportTextFormatter.format(report) == "2026-12-06\n[Baf2]\n1、修复接口 异常\n2、测试 通过\n3、保留  空格")
}
