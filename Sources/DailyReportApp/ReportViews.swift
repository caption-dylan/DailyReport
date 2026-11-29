import SwiftUI
import DailyReportCore

struct ReportEditor: View {
    @Bindable var model:AppModel
    @FocusState private var focused:String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var preview = false

    init(model: AppModel) {
        self.model = model
    }
    var body: some View { VStack(spacing:0) {
        VStack(alignment:.leading,spacing:12) {
            HStack { Button("日历",systemImage:"chevron.left"){Task{await model.back()}}; Text(model.report.date).font(.title2.bold()); Text(weekday(model.report.date)).foregroundStyle(.secondary); Spacer(); Button(model.saving){Task{_=await model.flush()}}.buttonStyle(.plain).foregroundStyle(.secondary); Button("预览",systemImage:"eye"){preview=true}; Button("复制日报",systemImage:"document.on.document"){Task{await model.copy()}}.buttonStyle(.borderedProminent) }
            HStack { Text("添加到").foregroundStyle(.secondary); Picker("添加目标",selection:$model.target){ForEach(DailyReportCore.Section.allCases,id:\.self){Text($0.title).tag($0)}}.pickerStyle(.segmented).labelsHidden().frame(width:220); Spacer() }
            FrequentProjects(model:model)
        }.padding(Design.padding).background(Color(nsColor:.windowBackgroundColor))
        Divider()
        ScrollViewReader { proxy in ScrollView { VStack(alignment:.leading,spacing:20) { ForEach(DailyReportCore.Section.allCases,id:\.self){section in
            VStack(alignment:.leading,spacing:12){ HStack{Text(section.title).font(.title3.bold()); Spacer(); Text("\(model.report.groups.filter{$0.section==section}.count) 个项目").foregroundStyle(.secondary).font(.caption)}
                if !model.report.groups.contains(where:{$0.section==section}) { Button {model.target=section;model.picker=true} label:{Label("添加项目",systemImage:"plus.circle").frame(maxWidth:.infinity,alignment:.leading).padding(16)}.buttonStyle(.plain).foregroundStyle(.secondary).overlay(RoundedRectangle(cornerRadius:8).strokeBorder(.secondary.opacity(0.25),style:StrokeStyle(lineWidth:1,dash:[4]))) }
                ForEach(model.report.groups.filter{$0.section==section}) { group in VStack(alignment:.leading,spacing:8){ HStack { Text(group.name).font(.headline); Spacer(); Button{model.move(group.id,-1)}label:{Image(systemName:"chevron.up")}.help("上移项目").accessibilityLabel("上移项目"); Button{model.move(group.id,1)}label:{Image(systemName:"chevron.down")}.help("下移项目").accessibilityLabel("下移项目"); Button{model.report.groups.removeAll{$0.id==group.id};model.changed()}label:{Image(systemName:"trash")}.help("删除项目").accessibilityLabel("删除项目") }.buttonStyle(.borderless)
                    TextEditor(text:Binding(get:{model.report.groups.first{$0.id==group.id}?.text ?? ""},set:{value in if let i=model.report.groups.firstIndex(where:{$0.id==group.id}){model.report.groups[i].text=value;model.changed()}})).font(.body).focused($focused,equals:group.id).scrollContentBackground(.hidden).frame(minHeight:100,idealHeight:CGFloat(max(4,group.text.components(separatedBy:"\n").count+1))*22).padding(5).background(Color(nsColor:.textBackgroundColor),in:RoundedRectangle(cornerRadius:6)).overlay(RoundedRectangle(cornerRadius:6).strokeBorder(focused==group.id ? Color.accentColor:Color.secondary.opacity(0.25),lineWidth:1)).accessibilityLabel("\(group.name)工作内容，每行一条")
                }.padding(14).background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:Design.radius)).id(group.id) }
            }
        } }.padding(Design.padding).frame(maxWidth:850) .frame(maxWidth:.infinity) }
        .onChange(of:model.focusGeneration){ _,_ in if let id=model.focusID{ if reduceMotion{proxy.scrollTo(id,anchor:.bottom)}else{withAnimation(.easeInOut(duration:0.2)){proxy.scrollTo(id,anchor:.bottom)}}; focused=id } }
        }
    }.sheet(isPresented:$preview){ VStack(alignment:.leading){ HStack{Text("日报预览").font(.title2.bold());Spacer();Button("复制日报"){Task{await model.copy()}};Button("关闭"){preview=false}}; ScrollView{Text(ReportTextFormatter.format(model.report)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)} }.padding(24).frame(minWidth:550,minHeight:500) }
    }
}
struct FrequentProjects: View {
    @Bindable var model:AppModel
    var body:some View { HStack(spacing:8){ Text("常用项目").font(.subheadline.weight(.medium)).fixedSize(); ViewThatFits(in:.horizontal){ ForEach(Array((0...min(model.frequent,model.available.count)).reversed()),id:\.self){ count in HStack(spacing:6){ ForEach(model.available.prefix(count)){p in Button{model.add(p)}label:{HStack(spacing:5){Image(systemName:"plus").font(.caption);Text(p.display).lineLimit(1).truncationMode(.tail);Text("\(p.count)").font(.caption).foregroundStyle(.secondary).fixedSize().monospacedDigit()}.padding(.horizontal,4).frame(maxWidth:155)}.help("\(p.display) · \(p.count) 次 · \(p.last ?? "未使用")").modifier(HoverButton())} }.fixedSize(horizontal:true,vertical:false) } }; Spacer(minLength:4); Button("搜索项目",systemImage:"magnifyingglass"){model.picker.toggle()}.fixedSize().popover(isPresented:$model.picker,arrowEdge:.bottom){ProjectPicker(model:model)}.help("搜索或创建项目 ⌘⇧A") } }
}
struct ProjectPicker:View {
    var model:AppModel
    @State private var query=""
    @State private var index=0
    @FocusState private var focused: Bool

    init(model: AppModel) {
        self.model = model
    }
    var normalized:String { ProjectNameNormalizer.clean(query) ?? "" }
    var results:[Project] { let q=ProjectNameNormalizer.key(normalized); return model.available.filter{ p in q.isEmpty || [p.name,p.alias,p.directory.map{URL(fileURLWithPath:$0).lastPathComponent} ?? ""].contains { raw in let s=ProjectNameNormalizer.key(raw); if s.contains(q){return true}; var it=s.makeIterator();return q.allSatisfy{ c in while let x=it.next(){if c==x{return true}};return false} } } }
    var canCreate:Bool { !normalized.isEmpty && !model.available.contains{[ $0.name,$0.alias ].map(ProjectNameNormalizer.key).contains(ProjectNameNormalizer.key(normalized))} }
    var count:Int { results.count+(canCreate ? 1:0) }
    func choose(){if results.indices.contains(index){model.add(results[index])}else if canCreate,index==results.count{Task{await model.create(normalized,addToReport:true)}}}
    var body:some View { VStack(alignment:.leading,spacing:10){ TextField("搜索或输入新项目名称",text:$query).textFieldStyle(.roundedBorder).focused($focused).onSubmit{choose()}.onKeyPress(.downArrow){index=min(max(0,count-1),index+1);return .handled}.onKeyPress(.upArrow){index=max(0,index-1);return .handled}.onChange(of:query){index=0}
        ScrollViewReader{proxy in ScrollView{VStack(spacing:2){ ForEach(Array(results.enumerated()),id:\.element.id){ i,p in Button{model.add(p)}label:{HStack{Image(systemName:"folder");Text(p.display).lineLimit(1);Spacer();Text("\(p.count) 次").monospacedDigit().foregroundStyle(.secondary).fixedSize();Image(systemName:"plus").foregroundStyle(Color.accentColor)}.padding(8).contentShape(Rectangle()).background(index==i ? Color.accentColor.opacity(0.13):Color.clear,in:RoundedRectangle(cornerRadius:5))}.buttonStyle(.plain).id(i).modifier(HoverButton()) }; if canCreate{Button{Task{await model.create(normalized,addToReport:true)}}label:{Label("创建项目「\(normalized)」",systemImage:"plus.circle").frame(maxWidth:.infinity,alignment:.leading).padding(8).background(index==results.count ? Color.accentColor.opacity(0.13):Color.clear,in:RoundedRectangle(cornerRadius:5))}.buttonStyle(.plain).id(results.count)}; if count==0{Text("输入项目名称以创建项目").foregroundStyle(.secondary).padding()} }}.onChange(of:index){proxy.scrollTo(index)} }.frame(maxHeight:310)
    }.padding(12).frame(width:390).onAppear{focused=true}.onExitCommand{model.picker=false} }
}
struct ReportDetail:View {
    var model:AppModel
    var body:some View { VStack(alignment:.leading,spacing:0){HStack{Button("日历",systemImage:"chevron.left"){Task{await model.back()}};Text(model.report.date).font(.title2.bold());Text(weekday(model.report.date)).foregroundStyle(.secondary);Spacer();Text("\(model.report.projectCount) 个项目 · \(model.report.itemCount) 条记录").foregroundStyle(.secondary);Button("复制日报",systemImage:"document.on.document"){Task{await model.copy()}}.buttonStyle(.borderedProminent).disabled(model.report.valid.isEmpty)}.padding(24);Divider();if model.report.valid.isEmpty{ContentUnavailableView("当天暂无日报记录",systemImage:"doc.text").frame(maxWidth:.infinity,maxHeight:.infinity)}else{ScrollView{Text(ReportTextFormatter.format(model.report)).font(.body).lineSpacing(6).textSelection(.enabled).frame(maxWidth:720,alignment:.leading).padding(30).frame(maxWidth:.infinity)}}} }
}
private func weekday(_ key:String)->String{let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.dateFormat="yyyy-MM-dd";guard let d=f.date(from:key)else{return ""};f.locale=Locale(identifier:"zh_CN");f.dateFormat="EEEE";return f.string(from:d)}
