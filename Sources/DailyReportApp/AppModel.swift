import SwiftUI
import AppKit
import DailyReportCore
import UniformTypeIdentifiers

@MainActor @Observable final class AppModel {
    enum Page: String, CaseIterable { case calendar = "日报日历", projects = "项目管理", settings = "设置"; var icon: String { switch self { case .calendar: "calendar"; case .projects: "folder"; case .settings: "gearshape" } } }
    let db: DatabaseManager
    var page: Page = .calendar
    var selected: String?
    var today = LocalDay.key()
    var report = Report(date: LocalDay.key())
    var projects: [Project] = []
    var reports: [String: Report] = [:]
    // Retain the query when opening a result and returning to the calendar.
    var calendarSearchQuery = ""
    var calendarSearchFocus = 0
    var saving = "已自动保存"
    var toast: String?
    var picker = false
    var target: DailyReportCore.Section = .work
    var focusID: String?
    var focusGeneration = 0
    var appearance = "system"
    var frequent = 6
    var firstWeekday = 2
    var previewNames = true
    var previewCount = true
    var root: URL?
    var autoScan = true
    var dirty = false
    var busy = false
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var activeSave: Task<Bool, Never>?
    init(db: DatabaseManager) { self.db=db }
    var editing: Bool {
        guard let selected else { return false }
        return LocalDay.editable(selected, today: today)
    }
    var available: [Project] { projects.filter(\.active) }
    var colorScheme: ColorScheme? { appearance == "light" ? .light : appearance == "dark" ? .dark : nil }
    func notify(_ value: String) { toast=value; toastTask?.cancel(); toastTask=Task { try? await Task.sleep(for:.seconds(3)); if !Task.isCancelled { toast=nil } } }
    func refresh() async throws { projects=try await db.projects(); reports=Dictionary(uniqueKeysWithValues:try await db.reports().map{($0.date,$0)}) }
    func start() async { do { try await loadSettings(); try await refresh(); if autoScan { await scan() } } catch { notify(error.localizedDescription) } }
    func loadSettings() async throws {
        appearance=try await db.setting("appearance") ?? "system"; frequent=min(12,max(1,Int(try await db.setting("frequent") ?? "6") ?? 6)); firstWeekday=min(7,max(1,Int(try await db.setting("firstWeekday") ?? "2") ?? 2)); previewNames=try await db.setting("previewNames") != "0"; previewCount=try await db.setting("previewCount") != "0"; autoScan=try await db.setting("autoScan") != "0"
        root=nil
        if let raw=try await db.setting("rootBookmark"), let data=Data(base64Encoded:raw) { var stale=false; root=try? URL(resolvingBookmarkData:data,options:[.withSecurityScope,.withoutUI],relativeTo:nil,bookmarkDataIsStale:&stale) }
    }
    func set(_ key:String,_ value:String) { Task { do { try await db.set(key,value) } catch { notify(error.localizedDescription) } } }
    func setRoot(_ url: URL?) async { do { if let url { let access=url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }; let data=try url.bookmarkData(options:.withSecurityScope,includingResourceValuesForKeys:nil,relativeTo:nil); try await db.set("rootBookmark",data.base64EncodedString()) } else { try await db.set("rootBookmark","") }; root=url; if url != nil { await scan() } } catch { notify(error.localizedDescription) } }
    func scan() async { guard let root else { return }; do { let folders=try await ProjectDirectoryScanner.folders(root); for folder in folders { _=try await db.createProject(folder.lastPathComponent,directory:folder.path) }; try await refresh(); notify("项目已刷新") } catch { notify("目录扫描失败：\(error.localizedDescription)") } }
    func tick() async { let next=LocalDay.key(); guard today != next else { return }; if editing, !(await flush()) { return }; today=next }
    func navigate(_ value: Page) async { guard !busy else { return }; busy=true; defer{busy=false}; guard await flush() else{return}; page=value; selected=nil }
    func open(_ date:String) async { guard !busy else{return}; if date > today { notify("未到填写时间"); return }; busy=true; defer{busy=false}; guard await flush() else {return}; do { let loaded=try await db.report(date); report=loaded; selected=date; page = .calendar; target = .work; saving="已自动保存" } catch { notify(error.localizedDescription) } }
    func back() async { await navigate(.calendar) }
    func updateText(_ value: String, groupID: String) {
        let normalized = ReportTextFormatter.normalizeTabs(value)
        guard let index = report.groups.firstIndex(where: { $0.id == groupID }),
              report.groups[index].text != normalized else { return }
        report.groups[index].text = normalized
        changed()
    }

    func changed() {
        revision += 1
        if !dirty { dirty = true }
        if saving != "保存中…" { saving = "保存中…" }
        pending?.cancel()
        pending = Task {
            do {
                try await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                _ = await persist()
            } catch {}
        }
    }

    // Only one database save can be in flight. A debounce cancellation must
    // never cancel a transaction or allow an older snapshot to overwrite a newer one.
    private func persist() async -> Bool {
        if let activeSave { return await activeSave.value }
        guard dirty else { return true }
        let task = Task { @MainActor [self] in
            defer { activeSave = nil }
            while dirty {
                let snapshot = report
                let version = revision
                do {
                    try await db.save(snapshot)
                    let saved = try await db.report(snapshot.date)
                    let previous = reports[snapshot.date]
                    let oldIDs = Set(previous?.groups.map(\.id) ?? [])
                    let newIDs = Set(saved.groups.map(\.id))
                    // Usage depends on non-empty report groups, not record count.
                    // Do not re-run the aggregate for ordinary text edits.
                    if oldIDs != newIDs {
                        let updatedProjects = try await db.projects()
                        if projects != updatedProjects { projects = updatedProjects }
                    }
                    // Keep the calendar cache consistent without loading all history.
                    if saved.groups.isEmpty {
                        if previous != nil { reports.removeValue(forKey: snapshot.date) }
                    } else if previous != saved {
                        reports[snapshot.date] = saved
                    }
                    if revision == version {
                        dirty = false
                        saving = "已自动保存"
                    }
                } catch {
                    saving = "保存失败 · 点击重试"
                    notify(error.localizedDescription)
                    return false
                }
            }
            return true
        }
        activeSave = task
        return await task.value
    }

    func flush() async -> Bool {
        pending?.cancel()
        pending = nil
        while dirty {
            if !(await persist()) { return false }
        }
        return true
    }
    func importReport(_ imported: ImportedReport, for date: String) async -> Bool {
        guard editing, selected == date, report.date == date,
              LocalDay.editable(date, today: LocalDay.key()), !busy else {
            notify("当前日期不可编辑")
            return false
        }
        busy = true
        defer { busy = false }
        // Finish any pre-existing edit before handing off the immutable snapshot.
        guard await flush() else { return false }
        guard LocalDay.editable(date, today: LocalDay.key()) else {
            notify("当前日期不可编辑")
            return false
        }
        do {
            let result = try await db.importReport(imported, into: report)
            // The actor has already committed the report. Publish only final values,
            // without scheduling another autosave or animating a large insertion.
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                if report != result.draft { report = result.draft }
                if projects != result.projects { projects = result.projects }
                if result.saved.groups.isEmpty {
                    if reports[date] != nil { reports.removeValue(forKey: date) }
                } else if reports[date] != result.saved {
                    reports[date] = result.saved
                }
                dirty = false
                saving = "已自动保存"
            }
            notify("日报已识别并保存")
            return true
        } catch {
            notify("识别失败：\(error.localizedDescription)")
            return false
        }
    }

    var canClearReport: Bool {
        guard page == .calendar, let selected, selected == report.date else { return false }
        return LocalDay.editable(selected, today: today)
    }

    func clearReport(for date: String) async {
        // Revalidate against the actual local date, not just the periodic UI clock.
        // A confirmation left open across midnight must not clear a read-only report.
        guard canClearReport, selected == date, report.date == date,
              LocalDay.editable(date, today: LocalDay.key()), !busy else {
            notify("当前日报不可清空")
            return
        }
        busy = true
        defer { busy = false }
        report.groups.removeAll()
        focusID = nil
        picker = false
        changed()
        if await flush() { notify("当前日期的日报已清空") }
    }

    func copy() async { guard selected != nil, await flush() else { return }; NSPasteboard.general.clearContents(); if NSPasteboard.general.setString(ReportTextFormatter.format(report),forType:.string) { notify("日报已复制") } else { notify("复制失败") } }
    func add(_ project: Project) { guard editing,!busy else { return }; let id:String; if let old=report.groups.first(where:{$0.projectID==project.id && $0.section==target}) { id=old.id } else { let g=ReportGroup(projectID:project.id,name:project.display,section:target); report.groups.append(g); id=g.id; changed() }; picker=false; focusID=id; focusGeneration += 1 }
    func create(_ raw:String, addToReport:Bool) async { do { let p=try await db.createProject(raw); try await refresh(); if addToReport { add(p) } } catch { notify(error.localizedDescription) } }
    func update(_ project:Project) async { do { try await db.updateProject(project); try await refresh() } catch { notify(error.localizedDescription) } }
    func hide(_ project:Project) async { do { try await db.deleteProject(project.id); try await refresh() } catch { notify(error.localizedDescription) } }
    func move(_ id:String,_ direction:Int) { guard let index=report.groups.firstIndex(where:{$0.id==id}) else{return}; let peers=report.groups.indices.filter{report.groups[$0].section==report.groups[index].section}; guard let p=peers.firstIndex(of:index), peers.indices.contains(p+direction) else{return}; report.groups.swapAt(index,peers[p+direction]); changed() }
    func backup() async { guard await flush() else{return}; let panel=NSSavePanel(); panel.nameFieldStringValue="DailyReport-\(today).sqlite"; guard panel.runModal() == .OK, let url=panel.url else{return}; do { try await db.backup(to:url); notify("备份已导出") } catch { notify(error.localizedDescription) } }
    func restore(_ url:URL) async { guard await flush() else{return}; do { let access=url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }; try await db.restore(from:url); selected=nil; try await loadSettings(); try await refresh(); notify("备份已恢复") } catch { notify(error.localizedDescription) } }
}
enum ProjectDirectoryScanner { static func folders(_ root:URL) async throws -> [URL] { try await Task.detached { let access=root.startAccessingSecurityScopedResource(); defer{if access{root.stopAccessingSecurityScopedResource()}}; return try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:[.isDirectoryKey],options:[.skipsHiddenFiles]).filter { (try? $0.resourceValues(forKeys:[.isDirectoryKey]).isDirectory) == true }.sorted{$0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending} }.value } }
