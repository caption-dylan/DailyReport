import Foundation

/// Parsed text is independent of the selected date and the project database.
public struct ImportedReport: Equatable, Sendable {
    public struct Group: Equatable, Sendable {
        public let name: String
        public let section: Section
        public let lines: [String]
    }
    public let sourceDate: String?
    public let groups: [Group]
}

public enum ReportImportError: LocalizedError, Equatable {
    case invalidLine(Int)
    case noRecords

    public var errorDescription: String? {
        switch self {
        case .invalidLine(let line): "第 \(line) 行无法识别，请先填写 [项目名称]，再填写工作内容。"
        case .noRecords: "没有识别到有效工作记录。"
        }
    }
}

public enum ReportImporter {
    public static func parse(_ text: String, defaultSection: Section = .work) throws -> ImportedReport {
        let lines = ReportTextFormatter.normalizeTabs(text).replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        var section = defaultSection
        var date: String?
        var name: String?
        var records: [String] = []
        var groups: [ImportedReport.Group] = []
        var first = true

        func finish() {
            if let name, !records.isEmpty {
                groups.append(.init(name: name, section: section, lines: records))
            }
            name = nil
            records = []
        }

        for (offset, raw) in lines.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if first {
                first = false
                if line.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil {
                    date = line
                    section = .work
                    continue
                }
            }
            if ["今日工作：", "今日工作:", "明日计划：", "明日计划:"].contains(line) {
                finish()
                section = line.hasPrefix("明日") ? .plan : .work
                continue
            }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                finish()
                guard let clean = ProjectNameNormalizer.clean(line) else {
                    throw ReportImportError.invalidLine(offset + 1)
                }
                name = clean
                continue
            }
            guard name != nil else { throw ReportImportError.invalidLine(offset + 1) }
            // Keep the original prefix and ordinary spaces after tab normalization.
            // The shared formatter strips numbering once when saving/exporting.
            if !ReportTextFormatter.items(raw).isEmpty { records.append(raw) }
        }
        finish()
        guard !groups.isEmpty else { throw ReportImportError.noRecords }
        return ImportedReport(sourceDate: date, groups: groups)
    }

    /// Append new lines only. Never overwrite the original draft or reorder groups.
    public static func merge(_ groups: [ImportedReport.Group], into report: Report,
                             resolvedProjects: [String: Project]) -> Report {
        var result = report
        for incoming in groups {
            guard let project = resolvedProjects[ProjectNameNormalizer.key(incoming.name)] else { continue }
            if let index = result.groups.firstIndex(where: {
                $0.projectID == project.id && $0.section == incoming.section
            }) {
                var seen = Set(result.groups[index].items)
                let added = incoming.lines.filter { raw in
                    guard let item = ReportTextFormatter.items(raw).first else { return false }
                    return seen.insert(item).inserted
                }
                if !added.isEmpty {
                    let separator = result.groups[index].text.isEmpty || result.groups[index].text.hasSuffix("\n") ? "" : "\n"
                    result.groups[index].text += separator + added.joined(separator: "\n")
                }
            } else {
                // Preserve repeated records intentionally present within a newly imported group.
                result.groups.append(.init(projectID: project.id, name: project.display,
                                           section: incoming.section, text: incoming.lines.joined(separator: "\n")))
            }
        }
        return result
    }
}

public extension LocalDay {
    /// Seven calendar dates, including today; calendar arithmetic handles DST.
    static func editable(_ date: String, today: String) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        guard date <= today, let end = formatter.date(from: today),
              let start = calendar.date(byAdding: .day, value: -6, to: end),
              let target = formatter.date(from: date),
              formatter.string(from: target) == date else { return false }
        return target >= start && target <= end
    }
}
