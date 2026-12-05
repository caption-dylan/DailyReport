import SwiftUI
import DailyReportCore

@MainActor private func previewModel(populated:Bool = false) -> AppModel {
    let url=FileManager.default.temporaryDirectory.appendingPathComponent("DailyReportPreview-\(UUID().uuidString).sqlite")
    let model=AppModel(db:try! DatabaseManager(url:url))
    if populated {
        model.projects=[Project(name:"QUANTVELO R2",count:86),Project(name:"Kuzno",count:72),Project(name:"Baf2",count:4),Project(name:"一个非常长的项目名称用于验证快捷栏截断",count:2)]
        model.selected=model.today
        model.report=Report(date:model.today,groups:model.projects.map{.init(projectID:$0.id,name:$0.name,section:.work,text:"处理线上问题\n测试接口并检查返回结果")})
        model.reports[model.today]=model.report
    }
    return model
}
#Preview("日历 · 空状态 · 浅色") { CalendarView(model:previewModel()).frame(width:980,height:720).preferredColorScheme(.light) }
#Preview("编辑 · 长名称 · 深色") { ReportEditor(model:previewModel(populated:true)).frame(width:980,height:720).preferredColorScheme(.dark) }
#Preview("历史详情") { ReportDetail(model:previewModel(populated:true)).frame(width:980,height:720) }
#Preview("项目管理") { ProjectManagement(model:previewModel(populated:true)).frame(width:980,height:720) }
#Preview("设置 · 无目录") { SettingsView(model:previewModel()).frame(width:980,height:720) }
#Preview("搜索项目") { ProjectPicker(model:previewModel(populated:true)) }


#Preview("350pt · 日历") {
    RootView(model: previewModel()).frame(width: 350, height: 540)
}
#Preview("350pt · 日报编辑") {
    ReportEditor(model: previewModel(populated: true))
        .environment(\.reportContentWidth, 350)
        .frame(width: 350, height: 540)
}
#Preview("350pt · 历史详情") {
    ReportDetail(model: previewModel(populated: true))
        .environment(\.reportContentWidth, 350)
        .frame(width: 350, height: 540)
}
#Preview("350pt · 项目管理") {
    ProjectManagement(model: previewModel(populated: true))
        .environment(\.reportContentWidth, 350)
        .frame(width: 350, height: 540)
}
#Preview("350pt · 设置 · 深色") {
    SettingsView(model: previewModel())
        .environment(\.reportContentWidth, 350)
        .frame(width: 350, height: 540)
        .preferredColorScheme(.dark)
}
#Preview("350pt · 搜索项目") {
    ProjectPicker(model: previewModel(populated: true))
        .environment(\.reportContentWidth, 350)
}
#Preview("1180pt · 默认窗口") {
    RootView(model: previewModel()).frame(width: 1180, height: 780)
}


#Preview("350pt · 日历 · 深色") {
    RootView(model: previewModel())
        .frame(width: 350, height: 540)
        .preferredColorScheme(.dark)
}

#Preview("1180pt · 默认窗口 · 深色") {
    RootView(model: previewModel())
        .frame(width: 1180, height: 780)
        .preferredColorScheme(.dark)
}
