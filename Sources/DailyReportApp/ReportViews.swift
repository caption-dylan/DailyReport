import SwiftUI
import AppKit
import DailyReportCore

struct ReportEditor: View {
    @Bindable var model:AppModel
    @Environment(\.reportContentWidth) private var width
    private var compact: Bool { width < Design.compactThreshold }
    @FocusState private var focused:String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var preview = false
    @State private var showImport = false
    @State private var clearDate: String?

    init(model: AppModel) {
        self.model = model
    }
    var body: some View { VStack(spacing:0) {
        VStack(alignment:.leading,spacing:12) {
            if compact {
                HStack(spacing: 6) {
                    Button { Task { await model.back() } } label: { Image(systemName: "chevron.left") }
                        .help("返回日历").accessibilityLabel("返回日历")
                    Text(model.report.date).font(.headline).monospacedDigit().lineLimit(1)
                    WindowZoomSpacer()
                    Button { Task { _ = await model.flush() } } label: {
                        Image(systemName: model.dirty ? "arrow.trianglehead.clockwise.rotate.90" : "checkmark.circle")
                    }.buttonStyle(.plain).help(model.saving).accessibilityLabel(model.saving)
                    Button { preview = true } label: { Image(systemName: "eye") }
                        .help("预览").accessibilityLabel("预览")
                    Button { Task { await model.copy() } } label: { Image(systemName: "document.on.document") }
                        .buttonStyle(.borderedProminent).help("复制日报").accessibilityLabel("复制日报")
                }
            } else {
                HStack { Button("日历",systemImage:"chevron.left"){Task{await model.back()}}; Text(model.report.date).font(.title2.weight(.semibold)).monospacedDigit(); Text(weekday(model.report.date)).foregroundStyle(.secondary); WindowZoomSpacer(); Button(model.saving){Task{_=await model.flush()}}.buttonStyle(.plain).foregroundStyle(.secondary); Button("预览",systemImage:"eye"){preview=true}; Button("复制日报",systemImage:"document.on.document"){Task{await model.copy()}}.buttonStyle(.borderedProminent) }
            }
            HStack(spacing: 8) {
                if !compact { Text("添加到").foregroundStyle(.secondary) }
                Picker("添加目标", selection: $model.target) {
                    ForEach(DailyReportCore.Section.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: compact ? 156 : 220)
                Spacer(minLength: 0)
                Button { showImport = true } label: {
                    Label("快速识别", systemImage: "text.viewfinder").labelStyle(AdaptiveLabelStyle(compact: compact))
                }.help("快速识别日报").disabled(model.busy)
                if model.canClearReport {
                    Button(role: .destructive) { clearDate = model.report.date } label: {
                        Label("清空日报", systemImage: "trash").labelStyle(AdaptiveLabelStyle(compact: compact))
                    }.help("清空日报").disabled(model.busy || model.report.groups.isEmpty)
                }
            }
            FrequentProjects(model:model)
        }.padding(Design.inset(for: width)).background(Color(nsColor:.windowBackgroundColor))
        Divider()
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(DailyReportCore.Section.allCases, id: \.self) { section in
                        let groups = model.report.groups.filter { $0.section == section }
                        HStack {
                            Label(section.title, systemImage: section == .work ? "checklist" : "calendar.badge.clock")
                                .font(.title3.weight(.semibold))
                            Spacer()
                            Text("\(groups.count) 个项目").foregroundStyle(.secondary).font(.caption)
                        }
                        .padding(.top, section == .plan ? 8 : 0)
                        if groups.isEmpty {
                            Button {
                                model.target = section
                                model.picker = true
                            } label: {
                                Label("添加项目", systemImage: "plus.circle")
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.primary)
                            .modifier(HoverButton())
                            .background(Design.surface, in: RoundedRectangle(cornerRadius: Design.radius))
                            .overlay(RoundedRectangle(cornerRadius: Design.radius).strokeBorder(
                                Design.separator, lineWidth: 0.5
                            ))
                        }
                        ForEach(groups) { group in
                            ReportEditorRow(group: group, model: model, focused: $focused, isFocused: focused == group.id)
                                .equatable()
                                .id(group.id)
                        }
                    }
                }
                .padding(Design.inset(for: width))
                .frame(maxWidth: 850)
                .frame(maxWidth: .infinity)
            }
        .onChange(of:model.focusGeneration){ _,_ in if let id=model.focusID{ if reduceMotion{proxy.scrollTo(id,anchor:.bottom)}else{withAnimation(.easeInOut(duration:0.2)){proxy.scrollTo(id,anchor:.bottom)}}; focused=id } }
        }
    }.sheet(isPresented:$preview){ VStack(alignment:.leading){ HStack{Text("日报预览").font(.title2.bold());Spacer();Button("复制日报"){Task{await model.copy()}};Button("关闭"){preview=false}}; ScrollView{Text(ReportTextFormatter.format(model.report)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)} }.padding(compact ? 12 : 24).frame(width: min(620, max(300, width - 24)), height: 410) }
        .sheet(isPresented: $showImport) {
            QuickReportImport(model: model, date: model.report.date, defaultSection: model.target)
        }
        .alert("清空日报？", isPresented: Binding(
            get: { clearDate != nil && model.canClearReport && clearDate == model.selected },
            set: { if !$0 { clearDate = nil } }
        ), presenting: clearDate) { date in
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) {
                focused = nil
                Task { await model.clearReport(for: date) }
            }
        } message: { date in
            Text("将清空 \(date) 的今日工作和明日计划。其他日期与项目库不会受影响。")
        }
        .onChange(of: model.canClearReport) { _, allowed in
            if !allowed { clearDate = nil }
        }
        .onChange(of: model.selected) { _, _ in clearDate = nil }
    }
}

private struct QuickReportImport: View {
    let model: AppModel
    let date: String
    let defaultSection: DailyReportCore.Section
    @Environment(\.reportContentWidth) private var width
    private var compact: Bool { width < Design.compactThreshold }
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var parsed: ImportedReport?
    @State private var error: String?
    @State private var applying = false
    @FocusState private var focused: Bool

    init(model: AppModel, date: String, defaultSection: DailyReportCore.Section) {
        self.model = model
        self.date = date
        self.defaultSection = defaultSection
    }

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 12) {
            Text("快速识别日报").font(.title2.bold())
            Text("目标日期：\(date) · 识别后追加至日报，不覆盖已有内容。")
                .foregroundStyle(.secondary)
            HStack {
                Text("粘贴日报原文").font(.headline)
                Spacer()
                Button {
                    if let value = NSPasteboard.general.string(forType: .string) { text = value }
                } label: {
                    Label("从剪贴板粘贴", systemImage: "clipboard").labelStyle(AdaptiveLabelStyle(compact: compact))
                }.help("从剪贴板粘贴").disabled(applying)
            }
            TextEditor(text: $text)
                .font(.body)
                .focused($focused)
                .frame(height: compact ? 145 : 220)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("[Baf2]\n1、处理线上问题\n2、测试接口\n\n明日计划：\n[其它]\n1、跟进问题")
                            .foregroundStyle(.tertiary).padding(12).allowsHitTesting(false)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(0.25)))
                .disabled(applying)
                .onChange(of: text) { parsed = nil; error = nil }
            if let parsed {
                if let source = parsed.sourceDate, source != date {
                    Label("原文日期 \(source)，将导入当前日期 \(date)。", systemImage: "calendar")
                        .foregroundStyle(.secondary)
                }
                Text("已识别 \(parsed.groups.count) 个项目分组 · \(parsed.groups.reduce(0) { $0 + $1.lines.count }) 条记录")
                    .font(.subheadline.weight(.medium))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(parsed.groups.enumerated()), id: \.offset) { _, group in
                            HStack {
                                Text(group.name).lineLimit(1)
                                Spacer()
                                Text(group.section.title).foregroundStyle(.secondary)
                                Text("\(group.lines.count) 条").monospacedDigit().foregroundStyle(.secondary)
                            }
                        }
                    }
                }.frame(maxHeight: 110)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .foregroundStyle(.red)
                    .font(.callout)
            }
            Text("未指定区域时，默认添加到\(defaultSection.title)。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("取消") { dismiss() }.disabled(applying)
                if let parsed {
                    Button {
                        guard !applying else { return }
                        applying = true
                        error = nil
                        focused = false
                        Task {
                            let success = await model.importReport(parsed, for: date)
                            if success {
                                dismiss()
                            } else {
                                applying = false
                                error = "导入未完成，请检查保存状态后重试。"
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if applying { ProgressView().controlSize(.small) }
                            Text(applying ? "导入中…" : "确认导入")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(applying)
                } else {
                    Button("识别") {
                        do { parsed = try ReportImporter.parse(text, defaultSection: defaultSection); error = nil }
                        catch let failure { error = failure.localizedDescription }
                    }.buttonStyle(.borderedProminent)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || applying)
                }
            }
        }
        .padding(compact ? 12 : 24)
        }
        .frame(width: min(580, max(300, width - 24)), height: compact ? 440 : 560)
        .interactiveDismissDisabled(applying)
        .onAppear { focused = true }
    }
}
// Isolate each editor so typing in one project does not rebuild other text editors.
private struct ReportEditorRow: View, Equatable {
    let group: ReportGroup
    let model: AppModel
    let focused: FocusState<String?>.Binding
    let isFocused: Bool

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.group == rhs.group && lhs.model === rhs.model && lhs.isFocused == rhs.isFocused
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(group.name, systemImage: "folder")
                    .font(.headline).lineLimit(1).truncationMode(.tail).help(group.name)
                Spacer()
                Button { model.move(group.id, -1) } label: { Image(systemName: "chevron.up") }
                    .help("上移项目").accessibilityLabel("上移项目")
                Button { model.move(group.id, 1) } label: { Image(systemName: "chevron.down") }
                    .help("下移项目").accessibilityLabel("下移项目")
                Button {
                    model.report.groups.removeAll { $0.id == group.id }
                    model.changed()
                } label: { Image(systemName: "trash") }
                    .help("删除项目").accessibilityLabel("删除项目")
            }.buttonStyle(.borderless)

            TextEditor(text: Binding(
                get: { group.text },
                set: { model.updateText($0, groupID: group.id) }
            ))
            .font(.body)
            .focused(focused, equals: group.id)
            .scrollContentBackground(.hidden)
            // Keep native multiline editing; let the enclosing report scroll view
            // handle scrolling while each editor follows its content's ideal height.
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 20)
            .padding(8)
            .background(Design.paper, in: RoundedRectangle(cornerRadius: Design.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: Design.controlRadius).strokeBorder(
                isFocused ? Color.accentColor : Design.separator,
                lineWidth: isFocused ? 1.5 : 0.5
            ))
            .accessibilityLabel("\(group.name)工作内容，每行一条")
        }
        .padding(14)
        .background(Design.surface, in: RoundedRectangle(cornerRadius: Design.radius))
        .overlay {
            RoundedRectangle(cornerRadius: Design.radius)
                .strokeBorder(Design.separator.opacity(0.55), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }
}

struct FrequentProjects: View {
    @Bindable var model: AppModel
    @Environment(\.reportContentWidth) private var width
    private var compact: Bool { width < Design.compactThreshold }

    private let chipWidth: CGFloat = 136
    private let chipSpacing: CGFloat = 6

    var body: some View {
        let candidates = Array(model.available.prefix(model.frequent))
        HStack(spacing: 8) {
            if !compact { Text("常用项目").font(.subheadline.weight(.medium)).fixedSize() }
            GeometryReader { geometry in
                let capacity = max(0, Int((geometry.size.width + chipSpacing) / (chipWidth + chipSpacing)))
                HStack(spacing: chipSpacing) {
                    ForEach(candidates.prefix(capacity)) { project in
                        Button { model.add(project) } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus").font(.caption)
                                Text(project.display).lineLimit(1).truncationMode(.tail)
                                Spacer(minLength: 2)
                                Text("\(project.count)").font(.caption)
                                    .foregroundStyle(.secondary).fixedSize().monospacedDigit()
                            }.padding(.horizontal, 4)
                        }
                        .frame(width: chipWidth)
                        .help("\(project.display) · \(project.count) 次 · \(project.last ?? "未使用")")
                        .modifier(HoverButton())
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }.frame(height: 28)
            Button { model.picker.toggle() } label: { Label("搜索项目", systemImage: "magnifyingglass").labelStyle(AdaptiveLabelStyle(compact: compact)) }
                .fixedSize()
                .popover(isPresented: $model.picker, arrowEdge: .bottom) { ProjectPicker(model: model) }
                .help("搜索或创建项目 ⌘⇧A")
        }
    }
}

struct ProjectPicker: View {
    private enum RowID: Hashable {
        case project(String)
        case create
    }

    let model: AppModel
    @Environment(\.reportContentWidth) private var width
    @State private var query = ""
    @State private var selection: RowID?
    @State private var searchIndex: ProjectSearchIndex
    @FocusState private var focused: Bool

    init(model: AppModel) {
        self.model = model
        _searchIndex = State(initialValue: ProjectSearchIndex(projects: model.available))
    }

    private func rowIDs(_ result: ProjectSearchIndex.Result) -> [RowID] {
        result.projects.map { .project($0.id) } + (result.createName == nil ? [] : [.create])
    }

    private func moveSelection(_ step: Int, in rows: [RowID]) {
        guard !rows.isEmpty else { selection = nil; return }
        let current = selection.flatMap { rows.firstIndex(of: $0) } ?? 0
        selection = rows[min(rows.count - 1, max(0, current + step))]
    }

    private func choose(_ id: RowID?, result: ProjectSearchIndex.Result) {
        guard let id else { return }
        switch id {
        case .project(let projectID):
            // Resolve by stable identity in the latest catalog, never by a row offset.
            guard result.projects.contains(where: { $0.id == projectID }),
                  let project = model.available.first(where: { $0.id == projectID }) else {
                searchIndex = ProjectSearchIndex(projects: model.available)
                return
            }
            model.add(project)
        case .create:
            guard let name = result.createName else { return }
            Task { await model.create(name, addToReport: true) }
        }
    }

    var body: some View {
        let result = searchIndex.search(query)
        let rows = rowIDs(result)
        let selected = selection.flatMap { rows.contains($0) ? $0 : nil } ?? rows.first
        VStack(alignment: .leading, spacing: 10) {
            TextField("搜索或输入新项目名称", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { choose(selected, result: result) }
                .onKeyPress(.downArrow) {
                    moveSelection(1, in: rows)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    moveSelection(-1, in: rows)
                    return .handled
                }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(result.projects) { project in
                            let id = RowID.project(project.id)
                            Button { choose(id, result: result) } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "folder")
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(project.name).lineLimit(1)
                                        if !project.alias.isEmpty && project.alias != project.name {
                                            Text("别名：\(project.alias)")
                                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    Text("\(project.count) 次").monospacedDigit().foregroundStyle(.secondary).fixedSize()
                                    Image(systemName: "plus").foregroundStyle(Color.accentColor)
                                }
                                .padding(8)
                                .contentShape(Rectangle())
                                .background(selected == id ? Color.accentColor.opacity(0.13) : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 5))
                            }
                            .buttonStyle(.plain)
                            .id(id)
                            .modifier(HoverButton())
                            .help([project.name, project.alias, project.directory ?? ""].filter { !$0.isEmpty }.joined(separator: "\n"))
                        }
                        if let name = result.createName {
                            Button { choose(.create, result: result) } label: {
                                Label("创建项目「\(name)」", systemImage: "plus.circle")
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                                    .background(selected == .create ? Color.accentColor.opacity(0.13) : Color.clear,
                                                in: RoundedRectangle(cornerRadius: 5))
                            }
                            .buttonStyle(.plain)
                            .id(RowID.create)
                        }
                        if rows.isEmpty {
                            Text(query.isEmpty ? "输入项目名称以创建项目" : "没有匹配的项目")
                                .foregroundStyle(.secondary).padding()
                        }
                    }
                }
                .onChange(of: selection) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
                .onChange(of: query) {
                    selection = rows.first
                    if let first = rows.first { proxy.scrollTo(first, anchor: .top) }
                }
                .onChange(of: rows) { _, newRows in
                    if let selection, newRows.contains(selection) { return }
                    selection = newRows.first
                }
            }.frame(height: 310)
        }
        .padding(12)
        .frame(width: min(390, max(280, width - 24)))
        .onAppear {
            searchIndex = ProjectSearchIndex(projects: model.available)
            selection = nil
            focused = true
        }
        .onChange(of: model.available) { _, projects in
            searchIndex = ProjectSearchIndex(projects: projects)
        }
        .onExitCommand { model.picker = false }
    }
}
struct ReportDetail: View {
    var model: AppModel
    @Environment(\.reportContentWidth) private var width
    private var compact: Bool { width < Design.compactThreshold }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button { Task { await model.back() } } label: {
                    Label("日历", systemImage: "chevron.left").labelStyle(AdaptiveLabelStyle(compact: compact))
                }.help("返回日历")
                Text(model.report.date).font(compact ? .headline : .title2.bold()).lineLimit(1)
                if !compact { Text(weekday(model.report.date)).foregroundStyle(.secondary) }
                WindowZoomSpacer()
                if !compact { summary }
                Button { Task { await model.copy() } } label: {
                    Label("复制日报", systemImage: "document.on.document").labelStyle(AdaptiveLabelStyle(compact: compact))
                }.buttonStyle(.borderedProminent).disabled(model.report.valid.isEmpty).help("复制日报")
            }.padding(Design.inset(for: width))
            if compact { summary.padding(.horizontal, 12).padding(.bottom, 8) }
            Divider()
            if model.report.valid.isEmpty {
                ContentUnavailableView("当天暂无日报记录", systemImage: "doc.text")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(ReportTextFormatter.format(model.report))
                        .font(.body).lineSpacing(6)
                        .textSelection(.enabled)
                        .frame(maxWidth: 720, alignment: .leading)
                        .padding(compact ? 14 : 28)
                        .background(Design.paper, in: RoundedRectangle(cornerRadius: Design.radius))
                        .overlay {
                            RoundedRectangle(cornerRadius: Design.radius)
                                .strokeBorder(Design.separator.opacity(0.55), lineWidth: 0.5)
                                .allowsHitTesting(false)
                        }
                        .padding(Design.inset(for: width))
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
    private var summary: some View {
        Text("\(model.report.projectCount) 个项目 · \(model.report.itemCount) 条记录")
            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
    }
}
private func weekday(_ key:String)->String{let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.dateFormat="yyyy-MM-dd";guard let d=f.date(from:key)else{return ""};f.locale=Locale(identifier:"zh_CN");f.dateFormat="EEEE";return f.string(from:d)}
