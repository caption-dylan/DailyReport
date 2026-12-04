import SwiftUI
import DailyReportCore
struct CalendarView: View {
    @Bindable var model:AppModel
    @FocusState private var searchFocused: Bool
    private var trimmedQuery: String {
        model.calendarSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    @Environment(\.reportContentWidth) private var width
    private var compact: Bool { width < Design.compactThreshold }
    @State private var month=Date.now
    @State private var jump = false

    init(model: AppModel) {
        self.model = model
    }
    var calendar:Calendar { var c=Calendar(identifier:.gregorian); c.firstWeekday=model.firstWeekday; return c }
    var start:Date { calendar.dateInterval(of:.month,for:month)?.start ?? month }
    var days:[Date?] { let leading=(calendar.component(.weekday,from:start)-calendar.firstWeekday+7)%7; let range=calendar.range(of:.day,in:.month,for:start) ?? 1..<32; var a=Array<Date?>(repeating:nil,count:leading); a += range.map { calendar.date(byAdding:.day,value:$0-1,to:start) }; while a.count%7 != 0 { a.append(nil) }; return a }
    var body: some View { VStack(alignment:.leading,spacing:compact ? 10 : 16) {
        searchField
        if !trimmedQuery.isEmpty {
            CalendarReportSearchResults(model: model, query: trimmedQuery)
        } else {
        HStack { Button { jump.toggle() } label:{ HStack { Text(month.formatted(.dateTime.year().month(.wide))).font(compact ? .headline : .title.bold()).lineLimit(1); Image(systemName:"chevron.down").font(.caption) } }.buttonStyle(.plain).popover(isPresented:$jump){ DatePicker("跳转年月",selection:$month,displayedComponents:.date).datePickerStyle(.graphical).padding().onChange(of:month){jump=false} }; WindowZoomSpacer(); Button { shift(-1) } label:{ Image(systemName:"chevron.left") }.help("上个月"); Button { shift(1) } label:{ Image(systemName:"chevron.right") }.help("下个月"); Button("今天"){month = .now}; Button { Task { await model.open(model.today) } } label: { Label("填写今日日报", systemImage: "square.and.pencil").labelStyle(AdaptiveLabelStyle(compact: compact)) }.buttonStyle(.borderedProminent).help("填写今日日报") }
        let weekdays=["日","一","二","三","四","五","六"]
        HStack(spacing:0){ ForEach(0..<7){ i in Text("周"+weekdays[(i+calendar.firstWeekday-1)%7]).font(.callout).foregroundStyle(.secondary).frame(maxWidth:.infinity) } }
        GeometryReader { geo in ScrollView { LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:1),count:7),spacing:1) { ForEach(days.indices,id:\.self){ i in if let date=days[i] { let key=LocalDay.key(date); DayCell(date:date,key:key,today:model.today,report:model.reports[key],showNames:model.previewNames,showCount:model.previewCount,compact:compact){Task{await model.open(key)}}.help(key > model.today ? "未到填写时间" : LocalDay.editable(key, today: model.today) ? "可填写或修改日报" : "历史日报 · 只读").frame(height:max(compact ? 44 : 66,(geo.size.height-CGFloat(days.count/7-1))/CGFloat(days.count/7))) } else { Color.clear.frame(height:max(compact ? 44 : 66,(geo.size.height-CGFloat(days.count/7-1))/CGFloat(days.count/7))) } } } } }
        }
    }
    .padding(Design.inset(for: width))
    .background(Color(nsColor:.windowBackgroundColor))
    .onChange(of: model.calendarSearchFocus) { _, _ in searchFocused = true }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("搜索全部日报、项目或日期", text: $model.calendarSearchQuery)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .accessibilityLabel("全局日报搜索")
                .onExitCommand {
                    model.calendarSearchQuery = ""
                    searchFocused = false
                }
            if !model.calendarSearchQuery.isEmpty {
                Button {
                    model.calendarSearchQuery = ""
                    searchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("清除搜索")
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
        .overlay {
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(searchFocused ? Color.accentColor : Color.secondary.opacity(0.25),
                              lineWidth: searchFocused ? 1.5 : 1)
        }
    }
    func shift(_ n:Int){if let d=calendar.date(byAdding:.month,value:n,to:month){month=d}}
}
struct DayCell:View { let date:Date,key:String,today:String,report:Report?,showNames:Bool,showCount:Bool; let compact: Bool; var action:()->Void
    var body:some View { Button(action:action){ VStack(alignment:.leading,spacing:5){ HStack{Text(date.formatted(.dateTime.day())).font(.headline).foregroundStyle(key == today ? Color.accentColor : key > today ? Color.secondary:Color.primary); Spacer(); if report != nil{Circle().fill(.green).frame(width:7,height:7)} }; if let report, !compact { Text("\(report.projectCount) 个项目" + (showCount ? " · \(report.itemCount) 条":"")).font(.caption).foregroundStyle(.secondary); if showNames {Text(report.valid.map(\.name).uniqued().prefix(2).joined(separator:" / ")).font(.caption).lineLimit(2).foregroundStyle(.secondary)} }; Spacer(minLength:0) }.padding(compact ? 4 : 9).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).contentShape(Rectangle()) }.buttonStyle(.plain).modifier(HoverButton()).overlay(Rectangle().strokeBorder(key == today ? Color.accentColor:Color.secondary.opacity(0.13),lineWidth:key == today ? 1.5:0.5)).accessibilityLabel(key + (report.map { "，\($0.projectCount) 个项目，\($0.itemCount) 条记录" } ?? "")) }
}
private extension Array where Element:Hashable { func uniqued()->[Element]{var seen=Set<Element>();return filter{seen.insert($0).inserted}} }
