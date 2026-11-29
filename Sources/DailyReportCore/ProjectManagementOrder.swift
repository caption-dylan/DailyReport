import Foundation

/// Keep hidden projects at the end regardless of the selected sort mode.
public enum ProjectManagementOrder {
    public static func rows(_ projects: [Project], search: String = "", byUsage: Bool = true) -> [Project] {
        let query = ProjectNameNormalizer.key(search)
        let matching = projects.filter {
            query.isEmpty || ProjectNameNormalizer.key($0.name + " " + $0.alias).contains(query)
        }
        let ordered = matching.sorted { lhs, rhs in
            if byUsage {
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                if lhs.last != rhs.last { return (lhs.last ?? "") > (rhs.last ?? "") }
                let a = ProjectNameNormalizer.key(lhs.name)
                let b = ProjectNameNormalizer.key(rhs.name)
                if a != b { return a < b }
            } else {
                let comparison = lhs.display.localizedStandardCompare(rhs.display)
                if comparison != .orderedSame { return comparison == .orderedAscending }
            }
            return lhs.id < rhs.id
        }
        return ordered.filter(\.active) + ordered.filter { !$0.active }
    }
}
