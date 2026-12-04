import Foundation

/// A single saved project/section match. The date is used to open the original report.
public struct ReportKeywordMatch: Identifiable, Equatable, Sendable {
    public var id: String { "\(date):\(groupID)" }
    public let date: String
    public let groupID: String
    public let projectName: String
    public let section: Section
    public let excerpt: String
}

public enum ReportKeywordSearch {
    /// Search saved history, including hidden/renamed projects' historical name snapshots.
    /// Literal substring matching is case-insensitive; no SQL or regex interpretation.
    public static func search(reports: [String: Report], query: String) -> [ReportKeywordMatch] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return [] }
        func contains(_ value: String) -> Bool {
            value.range(of: keyword, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        var result: [ReportKeywordMatch] = []
        for date in reports.keys.sorted(by: >) {
            if Task.isCancelled { return [] }
            guard let report = reports[date] else { continue }
            let dateMatches = contains(date)
            for group in report.groups {
                if Task.isCancelled { return [] }
                let lines = group.text.components(separatedBy: .newlines)
                    .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                guard !lines.isEmpty else { continue }
                let matchingLines = lines.filter(contains)
                guard dateMatches || contains(group.name) || !matchingLines.isEmpty else { continue }
                let excerptLines = matchingLines.isEmpty ? lines : matchingLines
                result.append(ReportKeywordMatch(
                    date: date, groupID: group.id, projectName: group.name,
                    section: group.section, excerpt: excerptLines.joined(separator: "\n")
                ))
            }
        }
        return result
    }
}
