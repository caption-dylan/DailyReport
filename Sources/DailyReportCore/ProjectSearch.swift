import Foundation

/// An immutable search index for a snapshot of the active project catalog.
/// Exact project names take precedence over aliases, directories and fuzzy matches.
public struct ProjectSearchIndex: Sendable {
    private struct Entry: Sendable {
        let project: Project
        let name: String
        let alias: String
        let directory: String

        init(_ project: Project) {
            self.project = project
            name = ProjectNameNormalizer.key(project.name)
            alias = ProjectNameNormalizer.key(project.alias)
            directory = ProjectNameNormalizer.key(project.directory.map {
                URL(fileURLWithPath: $0).lastPathComponent
            } ?? "")
        }

        func rank(_ query: String) -> Int? {
            if name == query { return 0 }
            if alias == query { return 1 }
            if directory == query { return 2 }
            let fields = [name, alias, directory]
            if fields.contains(where: { $0.hasPrefix(query) }) { return 3 }
            if fields.contains(where: { $0.contains(query) }) { return 4 }
            if fields.contains(where: { field in
                var iterator = field.makeIterator()
                return query.allSatisfy { character in
                    while let next = iterator.next() {
                        if next == character { return true }
                    }
                    return false
                }
            }) { return 5 }
            return nil
        }
    }

    public struct Result: Equatable, Sendable {
        public let projects: [Project]
        public let createName: String?
    }

    private let entries: [Entry]

    public init(projects: [Project]) {
        entries = projects.filter(\.active).map(Entry.init)
    }

    public func search(_ raw: String) -> Result {
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return Result(projects: entries.map(\.project), createName: nil)
        }
        guard let normalized = ProjectNameNormalizer.clean(raw) else {
            return Result(projects: [], createName: nil)
        }
        let key = ProjectNameNormalizer.key(normalized)
        let matches = entries.enumerated().compactMap { offset, entry -> (Int, Int, Project)? in
            guard let rank = entry.rank(key) else { return nil }
            return (rank, offset, entry.project)
        }.sorted {
            $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 < $1.0
        }
        // If a canonical name is an exact match, never substitute a similarly
        // named directory or another project's alias for that project.
        let exact = matches.filter { $0.0 == 0 }
        let visible = exact.isEmpty ? matches : exact
        let exists = entries.contains { $0.name == key || $0.alias == key }
        return Result(projects: visible.map { $0.2 }, createName: exists ? nil : normalized)
    }
}
