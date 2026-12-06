import Foundation

public enum Section: Int, CaseIterable, Codable, Sendable { case work = 1, plan = 2
    public var title: String { self == .work ? "今日工作" : "明日计划" }
}
public struct Project: Identifiable, Equatable, Sendable {
    public var id: String, name: String, alias: String, directory: String?, source: String, active: Bool, count: Int, last: String?
    public var display: String { alias.isEmpty ? name : alias }
    public init(id: String = UUID().uuidString, name: String, alias: String = "", directory: String? = nil, source: String = "manual", active: Bool = true, count: Int = 0, last: String? = nil) { self.id=id; self.name=name; self.alias=alias; self.directory=directory; self.source=source; self.active=active; self.count=count; self.last=last }
}
public struct ReportGroup: Identifiable, Equatable, Sendable {
    public var id: String, projectID: String, name: String, section: Section, text: String
    public init(id: String = UUID().uuidString, projectID: String, name: String, section: Section, text: String = "") { self.id=id; self.projectID=projectID; self.name=name; self.section=section; self.text=text }
    public var items: [String] { ReportTextFormatter.items(text) }
}
public struct Report: Equatable, Sendable {
    public var date: String, groups: [ReportGroup]
    public init(date: String, groups: [ReportGroup] = []) { self.date=date; self.groups=groups }
    public var valid: [ReportGroup] { groups.filter { !$0.items.isEmpty } }
    public var projectCount: Int { Set(valid.map(\.projectID)).count }
    public var itemCount: Int { valid.reduce(0) { $0 + $1.items.count } }
}
public enum ProjectNameNormalizer {
    public static func clean(_ raw: String) -> String? {
        guard raw.rangeOfCharacter(from: .newlines) == nil else { return nil }
        var name = raw.trimmingCharacters(in: .whitespaces)
        if name.hasPrefix("["), name.hasSuffix("]") { name = String(name.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces) }
        return name.isEmpty ? nil : name
    }
    public static func key(_ value: String) -> String { value.folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX")) }
}
public enum ReportTextFormatter {
    /// Replace tab stops with ordinary spaces without shifting UTF-16 caret offsets.
    public static func normalizeTabs(_ text: String) -> String {
        guard text.utf8.contains(9) else { return text }
        return text.replacingOccurrences(of: "\t", with: " ")
    }

    public static func items(_ raw: String) -> [String] {
        normalizeTabs(raw).replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n").compactMap { line in
            let value = line.replacingOccurrences(of: #"^\s*\d+(?:、|[.)．]\s+)\s*"#, with: "", options: .regularExpression)
            return value.trimmingCharacters(in: .whitespaces).isEmpty ? nil : value
        }
    }
    public static func format(_ report: Report) -> String {
        func section(_ type: Section) -> String { report.valid.filter { $0.section == type }.map { group in
            "[\(group.name)]\n" + group.items.enumerated().map { "\($0.offset + 1)、\($0.element)" }.joined(separator: "\n")
        }.joined(separator: "\n\n") }
        let work = section(.work), plan = section(.plan)
        var result = report.date
        if !work.isEmpty { result += "\n" + work }
        if !plan.isEmpty { result += (work.isEmpty ? "\n" : "\n\n") + "明日计划：\n" + plan }
        return result
    }
}
public enum LocalDay {
    public static func key(_ date: Date = .now) -> String { let f=DateFormatter(); f.calendar=Calendar(identifier: .gregorian); f.locale=Locale(identifier:"en_US_POSIX"); f.timeZone = .autoupdatingCurrent; f.dateFormat="yyyy-MM-dd"; return f.string(from:date) }
}
