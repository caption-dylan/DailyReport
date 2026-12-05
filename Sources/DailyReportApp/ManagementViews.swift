import SwiftUI
import AppKit
import UniformTypeIdentifiers
import DailyReportCore

struct ProjectManagement:View {
    var model:AppModel
    @Environment(\.reportContentWidth) private var width
    private var compact: Bool { width < Design.tableThreshold }
    @State private var search = ""
    @FocusState private var searchFocused: Bool
    @State private var newName = ""
    @State private var showNew = false
    @State private var byUsage = true
    @State private var edit: Project? = nil
    @State private var deletion: Project? = nil

    init(model: AppModel) {
        self.model = model
    }
    var rows: [Project] { ProjectManagementOrder.rows(model.projects, search: search, byUsage: byUsage) }
    var body:some View { VStack(alignment:.leading,spacing:12){ HStack{Text("项目管理").font(compact ? .title2.weight(.semibold) : .title.weight(.semibold));WindowZoomSpacer();Button{Task{await model.scan()}}label:{Label("刷新目录",systemImage:"arrow.clockwise").labelStyle(AdaptiveLabelStyle(compact:compact))}.help("刷新目录").disabled(model.root==nil);Button{newName="";showNew=true}label:{Label("新增项目",systemImage:"plus").labelStyle(AdaptiveLabelStyle(compact:compact))}.help("新增项目").buttonStyle(.borderedProminent)}; HStack{HStack(spacing:6){Image(systemName:"magnifyingglass").foregroundStyle(.secondary);TextField("搜索项目",text:$search).textFieldStyle(.plain).focused($searchFocused);if !search.isEmpty{Button{search="";searchFocused=true}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)}.buttonStyle(.plain).help("清除搜索").accessibilityLabel("清除搜索")}}.padding(.horizontal,9).frame(minHeight:30).background(Design.surface,in:RoundedRectangle(cornerRadius:Design.controlRadius)).overlay{RoundedRectangle(cornerRadius:Design.controlRadius).strokeBorder(searchFocused ? Color.accentColor : Design.separator,lineWidth:searchFocused ? 1.5 : 0.5).allowsHitTesting(false)}.frame(maxWidth:300);Toggle(isOn:$byUsage){Label("按使用次数排序",systemImage:"arrow.up.arrow.down").labelStyle(AdaptiveLabelStyle(compact:compact))}.toggleStyle(.checkbox).help("按使用次数排序");Spacer(minLength:0)}
        if rows.isEmpty{ContentUnavailableView(search.isEmpty ? "暂无项目" : "没有匹配的项目",systemImage:search.isEmpty ? "folder" : "magnifyingglass",description:Text(search.isEmpty ? "可直接新建项目，也可在设置中选择项目目录。" : "请尝试其他项目名称或别名。")).frame(maxWidth:.infinity,maxHeight:.infinity)}else if compact { compactList } else{Table(rows){TableColumn("项目名称"){p in Text(p.name).lineLimit(1)};TableColumn("别名"){p in Text(p.alias.isEmpty ? "—":p.alias).lineLimit(1)};TableColumn("来源"){p in Text(p.source=="manual" ? "手动":"目录")}.width(min:45,ideal:60);TableColumn("使用次数"){p in Text("\(p.count)").monospacedDigit().lineLimit(1).frame(maxWidth:.infinity,alignment:.trailing)}.width(min:55,ideal:70);TableColumn("最近使用"){p in Text(p.last ?? "—").lineLimit(1)}.width(min:80,ideal:100);TableColumn("目录状态"){p in Text(p.directory.map{FileManager.default.fileExists(atPath:$0) ? "有效":"不可访问"} ?? "未关联").lineLimit(1)}.width(min:65,ideal:85);TableColumn("显示状态"){p in visibilityStatus(p)}.width(min:60,ideal:76);TableColumn("操作"){p in HStack(spacing:8){Button{edit=p}label:{Image(systemName:"pencil")}.help("编辑").accessibilityLabel("编辑项目");Button{var value=p;value.active.toggle();Task{await model.update(value)}}label:{Image(systemName:p.active ? "eye.slash":"eye")}.help(p.active ? "隐藏":"恢复");Button{deletion=p}label:{Image(systemName:"trash")}.help("删除项目")}.buttonStyle(.borderless)}.width(min:75,ideal:95)}}
    }.padding(Design.inset(for: width)).sheet(isPresented:$showNew){VStack(alignment:.leading,spacing:16){Text("新增项目").font(.headline);TextField("项目名称",text:$newName).onSubmit{create()};HStack{Spacer();Button("取消"){showNew=false};Button("创建"){create()}.buttonStyle(.borderedProminent).disabled(ProjectNameNormalizer.clean(newName)==nil)}}.padding(16).frame(width:min(360,max(280,width-24)))}.sheet(item:$edit){p in ProjectEdit(project:p){updated in Task{await model.update(updated)}}}.alert("删除项目？",isPresented:Binding(get:{deletion != nil},set:{if !$0{deletion=nil}})){Button("取消",role:.cancel){deletion=nil};Button("删除",role:.destructive){if let p=deletion{Task{await model.hide(p)}};deletion=nil}}message:{Text("项目将停用，历史日报及使用记录会保留。")}}
    private func visibilityStatus(_ project: Project) -> some View {
        Label(project.active ? "显示中" : "已隐藏", systemImage: project.active ? "eye" : "eye.slash")
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .accessibilityLabel(project.active ? "显示状态：显示中" : "显示状态：已隐藏")
    }

    private var compactList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { p in
                    HStack(spacing: 8) {
                        Image(systemName: "folder")
                            .foregroundStyle(.secondary)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(p.display).font(.body.weight(.medium)).lineLimit(1).help(p.display)
                                visibilityStatus(p).fixedSize()
                            }
                            Text([p.source == "manual" ? "手动" : "目录", p.last ?? "未使用", p.directory.map { FileManager.default.fileExists(atPath: $0) ? "有效" : "不可访问" } ?? "未关联"].joined(separator: " · "))
                                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 2)
                        Text("\(p.count)").monospacedDigit().foregroundStyle(.secondary).fixedSize().help("使用次数")
                        Menu {
                            Button("编辑") { edit = p }
                            Button(p.active ? "隐藏" : "恢复") {
                                var value = p
                                value.active.toggle()
                                Task { await model.update(value) }
                            }
                            Button("删除", role: .destructive) { deletion = p }
                        } label: { Image(systemName: "ellipsis.circle") }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .help("项目操作")
                    }.padding(.vertical, 10).padding(.horizontal, 8)
                    .modifier(HoverButton())
                    Divider()
                }
            }
        }
    }
    func create(){let name=newName;showNew=false;Task{await model.create(name,addToReport:false)}}
}
struct ProjectEdit:View { @Environment(\.reportContentWidth) private var width; @State private var project: Project;var save:(Project)->Void;@Environment(\.dismiss) private var dismiss;init(project: Project, save: @escaping (Project) -> Void) { _project = State(initialValue: project); self.save = save };var body:some View{VStack(alignment:.leading,spacing:14){Text("编辑项目").font(.headline);TextField("名称",text:$project.name);TextField("显示别名",text:$project.alias);HStack{Spacer();Button("取消"){dismiss()};Button("保存"){save(project);dismiss()}.buttonStyle(.borderedProminent).disabled(ProjectNameNormalizer.clean(project.name)==nil)}}.padding(16).frame(width:min(360,max(280,width-24)))} }
struct SettingsView:View {
    @Bindable var model:AppModel
    @Environment(\.reportContentWidth) private var width
    private var compact: Bool { width < Design.compactThreshold }
    private enum ImportTarget {
        case directory
        case backup

        var contentTypes: [UTType] {
            switch self {
            case .directory: [.folder]
            case .backup: [UTType(filenameExtension: "sqlite") ?? .data]
            }
        }
    }

    @State private var importTarget: ImportTarget = .directory
    @State private var showImporter = false
    @State private var restoreURL: URL? = nil

    init(model: AppModel) {
        self.model = model
    }
    var body:some View { VStack(alignment:.leading,spacing:12){HStack { Text("设置").font(compact ? .title2.weight(.semibold) : .title.weight(.semibold)); WindowZoomSpacer() }.padding(.horizontal,Design.inset(for:width)).padding(.top,Design.inset(for:width));Form{
        SwiftUI.Section("常规"){Picker("外观",selection:$model.appearance){Text("跟随系统").tag("system");Text("浅色模式").tag("light");Text("黑暗模式").tag("dark")}.onChange(of:model.appearance){model.set("appearance",model.appearance)};Stepper("常用项目数量：\(model.frequent)",value:$model.frequent,in:1...12).onChange(of:model.frequent){model.set("frequent",String(model.frequent))}}
        SwiftUI.Section("项目目录"){VStack(alignment:.leading,spacing:4){Text("根目录");Text(model.root?.path ?? "未设置项目目录，可直接输入项目名称使用。").font(.caption).foregroundStyle(.secondary).textSelection(.enabled).lineLimit(3)};ViewThatFits(in:.horizontal){HStack{directoryButtons};VStack(alignment:.leading){directoryButtons}}.buttonStyle(.bordered);Toggle("启动时自动扫描",isOn:$model.autoScan).onChange(of:model.autoScan){model.set("autoScan",model.autoScan ? "1":"0")}}
        SwiftUI.Section("日历"){Picker("每周起始日",selection:$model.firstWeekday){ForEach(1...7,id:\.self){i in Text(["星期日","星期一","星期二","星期三","星期四","星期五","星期六"][i-1]).tag(i)}}.onChange(of:model.firstWeekday){model.set("firstWeekday",String(model.firstWeekday))};Toggle("显示项目名称预览",isOn:$model.previewNames).onChange(of:model.previewNames){model.set("previewNames",model.previewNames ? "1":"0")};Toggle("显示工作记录数量",isOn:$model.previewCount).onChange(of:model.previewCount){model.set("previewCount",model.previewCount ? "1":"0")}}
        SwiftUI.Section("数据管理"){VStack(alignment:.leading,spacing:4){Text("数据库");Text(model.db.url.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled).lineLimit(3)};Button("在 Finder 中打开数据目录"){NSWorkspace.shared.open(model.db.url.deletingLastPathComponent())};Button("导出 SQLite 备份"){Task{await model.backup()}};Button("恢复备份",role:.destructive){presentImporter(.backup)}}
    }.formStyle(.grouped)}.fileImporter(isPresented: $showImporter, allowedContentTypes: importTarget.contentTypes) { result in
        handleImport(result)
    }.alert("恢复备份？",isPresented:Binding(get:{restoreURL != nil},set:{if !$0{restoreURL=nil}})){Button("取消",role:.cancel){restoreURL=nil};Button("恢复",role:.destructive){if let url=restoreURL{Task{await model.restore(url)}};restoreURL=nil}}message:{Text("将校验备份并替换当前数据。建议先导出当前数据库。")}}

    @ViewBuilder private var directoryButtons: some View {
        Button("选择目录") { presentImporter(.directory) }
        Button("清除目录") { Task { await model.setRoot(nil) } }.disabled(model.root == nil)
        Button("手动刷新") { Task { await model.scan() } }.disabled(model.root == nil)
    }

    private func presentImporter(_ target: ImportTarget) {
        guard !showImporter else { return }
        importTarget = target
        showImporter = true
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            switch importTarget {
            case .directory:
                Task { await model.setRoot(url) }
            case .backup:
                restoreURL = url
            }
        case .failure(let error):
            model.notify("选择失败：\(error.localizedDescription)")
        }
    }

}
