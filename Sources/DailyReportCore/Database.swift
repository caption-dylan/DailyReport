import Foundation
import CSQLite

public struct DatabaseError: Error, LocalizedError, Sendable { public let message: String; public init(_ message: String) { self.message=message }; public var errorDescription: String? { message } }
private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
private final class Connection: @unchecked Sendable {
    let handle: OpaquePointer
    init(_ path: String) throws { var h: OpaquePointer?; let rc=sqlite3_open_v2(path,&h,SQLITE_OPEN_READWRITE|SQLITE_OPEN_CREATE|SQLITE_OPEN_FULLMUTEX,nil); guard rc == SQLITE_OK, let h else { if let h { sqlite3_close(h) }; throw DatabaseError("无法打开数据库") }; handle=h; sqlite3_busy_timeout(h,5000) }
    deinit { sqlite3_close(handle) }
    func error() -> DatabaseError { DatabaseError(String(cString:sqlite3_errmsg(handle))) }
    func script(_ sql: String) throws { guard sqlite3_exec(handle,sql,nil,nil,nil) == SQLITE_OK else { throw error() } }
    @discardableResult func query(_ sql: String,_ args: [String?] = []) throws -> [[String?]] {
        var st: OpaquePointer?; guard sqlite3_prepare_v2(handle,sql,-1,&st,nil) == SQLITE_OK, let st else { throw error() }; defer { sqlite3_finalize(st) }
        for (i,arg) in args.enumerated() { let rc = arg.map { sqlite3_bind_text(st,Int32(i+1),$0,-1,transient) } ?? sqlite3_bind_null(st,Int32(i+1)); guard rc == SQLITE_OK else { throw error() } }
        var rows:[[String?]]=[]; while true { switch sqlite3_step(st) { case SQLITE_DONE: return rows; case SQLITE_ROW: rows.append((0..<sqlite3_column_count(st)).map { sqlite3_column_text(st,$0).map { String(cString:$0) } }); default: throw error() } }
    }
    func transaction<T>(_ body: () throws -> T) throws -> T { try script("BEGIN IMMEDIATE"); do { let result = try body(); try script("COMMIT"); return result } catch { try? script("ROLLBACK"); throw error } }
    func copy(to dest: Connection) throws { guard let backup=sqlite3_backup_init(dest.handle,"main",handle,"main") else { throw dest.error() }; let rc=sqlite3_backup_step(backup,-1); let finish=sqlite3_backup_finish(backup); guard rc == SQLITE_DONE, finish == SQLITE_OK else { throw dest.error() } }
}
public actor DatabaseManager {
    private let db: Connection
    // Immutable, Sendable metadata; reading the path does not access SQLite.
    public nonisolated let url: URL
    public init(url: URL) throws {
        self.url=url; try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true); let c=try Connection(url.path); db=c
        try c.script("PRAGMA foreign_keys=ON; PRAGMA journal_mode=WAL;")
        let version=try c.query("PRAGMA user_version").first?.first ?? nil
        if version == "0" { try c.transaction { try c.script("""
        CREATE TABLE project(id TEXT PRIMARY KEY,name TEXT NOT NULL,normalized_name TEXT NOT NULL UNIQUE,alias TEXT NOT NULL DEFAULT '',directory_path TEXT,source_type TEXT NOT NULL,is_active INTEGER NOT NULL DEFAULT 1,create_time TEXT DEFAULT CURRENT_TIMESTAMP,update_time TEXT DEFAULT CURRENT_TIMESTAMP);
        CREATE TABLE daily_report(id TEXT PRIMARY KEY,report_date TEXT NOT NULL UNIQUE,create_time TEXT DEFAULT CURRENT_TIMESTAMP,update_time TEXT DEFAULT CURRENT_TIMESTAMP);
        CREATE TABLE daily_report_project(id TEXT PRIMARY KEY,report_id TEXT NOT NULL REFERENCES daily_report(id) ON DELETE CASCADE,project_id TEXT NOT NULL REFERENCES project(id),project_name TEXT NOT NULL,section_type INTEGER NOT NULL CHECK(section_type IN(1,2)),sort_num INTEGER NOT NULL,create_time TEXT DEFAULT CURRENT_TIMESTAMP,update_time TEXT DEFAULT CURRENT_TIMESTAMP,UNIQUE(report_id,section_type,project_id));
        CREATE TABLE daily_report_item(id TEXT PRIMARY KEY,report_project_id TEXT NOT NULL REFERENCES daily_report_project(id) ON DELETE CASCADE,content TEXT NOT NULL,sort_num INTEGER NOT NULL,create_time TEXT DEFAULT CURRENT_TIMESTAMP,update_time TEXT DEFAULT CURRENT_TIMESTAMP);
        CREATE TABLE app_setting(key TEXT PRIMARY KEY,value TEXT NOT NULL,update_time TEXT DEFAULT CURRENT_TIMESTAMP);
        CREATE INDEX idx_group_project ON daily_report_project(project_id); CREATE INDEX idx_item_group ON daily_report_item(report_project_id,sort_num); PRAGMA user_version=1;
        """) } } else if version != "1" { throw DatabaseError("不支持的数据库版本") }
    }
    public func projects() throws -> [Project] {
        try db.query("""
        SELECT p.id,p.name,p.alias,p.directory_path,p.source_type,p.is_active,COUNT(u.id),MAX(u.report_date) FROM project p LEFT JOIN (SELECT g.id,g.project_id,r.report_date FROM daily_report_project g JOIN daily_report r ON r.id=g.report_id WHERE EXISTS(SELECT 1 FROM daily_report_item i WHERE i.report_project_id=g.id AND trim(i.content)!='')) u ON u.project_id=p.id GROUP BY p.id ORDER BY COUNT(u.id) DESC,MAX(u.report_date) DESC,p.normalized_name,p.id
        """).map { Project(id:$0[0]!,name:$0[1]!,alias:$0[2]!,directory:$0[3],source:$0[4]!,active:$0[5]=="1",count:Int($0[6] ?? "0") ?? 0,last:$0[7]) }
    }
    public func createProject(_ raw: String, directory: String? = nil) throws -> Project {
        guard let name=ProjectNameNormalizer.clean(raw) else { throw DatabaseError("项目名称无效") }; let key=ProjectNameNormalizer.key(name)
        let all=try projects(); let exact=all.filter { ProjectNameNormalizer.key($0.name)==key || (!$0.alias.isEmpty && ProjectNameNormalizer.key($0.alias)==key) || (directory != nil && $0.directory==directory) }
        if exact.count > 1 { throw DatabaseError("项目名称冲突：\(name)") }
        if var p=exact.first { if let directory, p.directory == nil { p.directory=directory; p.source="directory"; try updateProject(p) }; if directory == nil && !p.active { p.active=true; try updateProject(p) }; return p }
        let p=Project(name:name,directory:directory,source:directory == nil ? "manual":"directory"); try db.query("INSERT INTO project(id,name,normalized_name,alias,directory_path,source_type,is_active) VALUES(?,?,?,?,?,?,1)",[p.id,p.name,key,p.alias,p.directory,p.source]); return p
    }
    public func updateProject(_ p: Project) throws { guard let name=ProjectNameNormalizer.clean(p.name), p.alias.isEmpty || ProjectNameNormalizer.clean(p.alias) != nil else { throw DatabaseError("名称无效") }; let alias=p.alias.isEmpty ? "" : ProjectNameNormalizer.clean(p.alias)!; let all=try projects(); let keys=[name,alias].filter{ !$0.isEmpty }.map(ProjectNameNormalizer.key); guard !all.contains(where: { $0.id != p.id && ([ $0.name,$0.alias ].filter{ !$0.isEmpty }.map(ProjectNameNormalizer.key).contains(where:keys.contains)) }) else { throw DatabaseError("项目名称或别名已存在") }; try db.query("UPDATE project SET name=?,normalized_name=?,alias=?,directory_path=?,source_type=?,is_active=?,update_time=CURRENT_TIMESTAMP WHERE id=?",[name,ProjectNameNormalizer.key(name),alias,p.directory,p.source,p.active ? "1":"0",p.id]) }
    public func deleteProject(_ id: String) throws { try db.query("UPDATE project SET is_active=0,update_time=CURRENT_TIMESTAMP WHERE id=?",[id]) }
    public func save(_ report: Report) throws {
        _ = try db.transaction { try writeReport(report) }
    }

    // The caller owns the transaction. Normalize each group's records only once.
    private func writeReport(_ report: Report) throws -> Report {
        let groups = report.groups.compactMap { group -> (ReportGroup, [String])? in
            let items = group.items
            return items.isEmpty ? nil : (group, items)
        }
        let existing = try db.query("SELECT id FROM daily_report WHERE report_date=?", [report.date]).first?[0]
        if groups.isEmpty {
            if let existing { try db.query("DELETE FROM daily_report WHERE id=?", [existing]) }
            return Report(date: report.date)
        }
        let id = existing ?? UUID().uuidString
        try db.query("INSERT INTO daily_report(id,report_date) VALUES(?,?) ON CONFLICT(report_date) DO UPDATE SET update_time=CURRENT_TIMESTAMP", [id, report.date])
        try db.query("DELETE FROM daily_report_project WHERE report_id=?", [id])
        var saved: [ReportGroup] = []
        for (n, pair) in groups.enumerated() {
            let (group, items) = pair
            try db.query("INSERT INTO daily_report_project(id,report_id,project_id,project_name,section_type,sort_num) VALUES(?,?,?,?,?,?)", [group.id,id,group.projectID,group.name,String(group.section.rawValue),String(n)])
            for (i, item) in items.enumerated() {
                try db.query("INSERT INTO daily_report_item(id,report_project_id,content,sort_num) VALUES(?,?,?,?)", [UUID().uuidString,group.id,item,String(i)])
            }
            var normalized = group
            normalized.text = items.joined(separator: "\n")
            saved.append(normalized)
        }
        return Report(date: report.date, groups: Section.allCases.flatMap { section in saved.filter { $0.section == section } })
    }

    /// Resolve projects, merge text and persist atomically on the database actor.
    /// The draft must have been flushed by the caller before importing.
    public func importReport(_ imported: ImportedReport, into draft: Report) throws -> (draft: Report, saved: Report, projects: [Project]) {
        try db.transaction {
            let catalog = try db.query("SELECT id,name,alias,directory_path,source_type,is_active FROM project").map {
                Project(id: $0[0]!, name: $0[1]!, alias: $0[2]!, directory: $0[3], source: $0[4]!, active: $0[5] == "1")
            }
            var byID: [String: Project] = [:]
            var byName: [String: Set<String>] = [:]
            for project in catalog {
                byID[project.id] = project
                for name in [project.name, project.alias] where !name.isEmpty {
                    byName[ProjectNameNormalizer.key(name), default: []].insert(project.id)
                }
            }
            var resolved: [String: Project] = [:]
            for group in imported.groups {
                let key = ProjectNameNormalizer.key(group.name)
                if resolved[key] != nil { continue }
                let matches = byName[key] ?? []
                guard matches.count <= 1 else { throw DatabaseError("项目名称冲突：\(group.name)") }
                var project: Project
                if let id = matches.first, let existing = byID[id] {
                    project = existing
                    if !project.active {
                        try db.query("UPDATE project SET is_active=1,update_time=CURRENT_TIMESTAMP WHERE id=?", [id])
                        project.active = true
                        byID[id] = project
                    }
                } else {
                    project = Project(name: group.name)
                    try db.query("INSERT INTO project(id,name,normalized_name,alias,directory_path,source_type,is_active) VALUES(?,?,?,?,?,?,1)", [project.id,project.name,key,project.alias,project.directory,project.source])
                    byID[project.id] = project
                    byName[key, default: []].insert(project.id)
                }
                resolved[key] = project
            }
            let merged = ReportImporter.merge(imported.groups, into: draft, resolvedProjects: resolved)
            let saved = merged == draft ? try report(draft.date) : try writeReport(merged)
            return (merged, saved, try projects())
        }
    }
    public func report(_ date: String) throws -> Report { let groups=try db.query("SELECT g.id,g.project_id,g.project_name,g.section_type FROM daily_report_project g JOIN daily_report r ON r.id=g.report_id WHERE r.report_date=? ORDER BY g.section_type,g.sort_num",[date]); return Report(date:date,groups:try groups.map { g in let items=try db.query("SELECT content FROM daily_report_item WHERE report_project_id=? ORDER BY sort_num",[g[0]]).compactMap{$0[0]}; return ReportGroup(id:g[0]!,projectID:g[1]!,name:g[2]!,section:Section(rawValue:Int(g[3]!)!)!,text:items.joined(separator:"\n")) }) }
    public func reports() throws -> [Report] { try db.query("SELECT report_date FROM daily_report ORDER BY report_date").compactMap{$0[0]}.map{try report($0)} }
    public func setting(_ key: String) throws -> String? { try db.query("SELECT value FROM app_setting WHERE key=?",[key]).first?[0] }
    public func set(_ key:String,_ value:String) throws { try db.query("INSERT INTO app_setting(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value,update_time=CURRENT_TIMESTAMP",[key,value]) }
    public func backup(to url: URL) throws { guard url.standardizedFileURL != self.url.standardizedFileURL else { throw DatabaseError("不能覆盖当前数据库") }; guard !FileManager.default.fileExists(atPath:url.path) else { throw DatabaseError("请选择不存在的备份文件") }; let dest=try Connection(url.path); try db.copy(to:dest) }
    public func restore(from url: URL) throws { guard url.standardizedFileURL != self.url.standardizedFileURL, FileManager.default.fileExists(atPath:url.path) else { throw DatabaseError("备份路径无效") }; let source=try Connection(url.path); guard try source.query("PRAGMA integrity_check").first?[0] == "ok", try source.query("PRAGMA user_version").first?[0] == "1", try source.query("PRAGMA foreign_key_check").isEmpty else { throw DatabaseError("备份校验失败") }; let names=try source.query("SELECT name FROM sqlite_master WHERE type='table'").compactMap{$0[0]}; guard Set(["project","daily_report","daily_report_project","daily_report_item","app_setting"]).isSubset(of:Set(names)) else { throw DatabaseError("备份表结构不完整") }; try source.copy(to:db) }
}
