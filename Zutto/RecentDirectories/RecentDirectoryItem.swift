//
//  RecentDirectoryItem.swift
//  Zutto
//

/// A recent directory as a menu shows it.
nonisolated struct RecentDirectoryItem: Hashable, Sendable, Identifiable {
    let directory: RecentDirectory

    /// Its name, with as much of its path before it as tells it from the others shown,
    /// and its machine behind it: `api`, `work/api`, `api — Playground`.
    let title: String

    /// Whether its machine takes a workspace now.
    let isEnabled: Bool

    var id: RecentDirectory.ID { directory.id }
}

nonisolated extension RecentDirectoryItem {
    /// The titles of directories that are shown together, in their order.
    static func titles(of directories: [RecentDirectory]) -> [String] {
        directories.map { directory in
            let others = directories.filter { $0.machine == directory.machine && $0 != directory }
            let depth = directory.path.split(separator: "/").count
            var shown = 1

            while shown <= depth, others.contains(where: { end(of: $0.path, shown) == end(of: directory.path, shown) }) {
                shown += 1
            }

            let name = end(of: directory.path, shown)

            return directory.machine.map { "\(name) — \($0)" } ?? name
        }
    }

    /// The last so many names of a path, or the whole path when it has fewer.
    private static func end(of path: String, _ count: Int) -> String {
        let names = path.split(separator: "/")

        return count > names.count ? path : names.suffix(count).joined(separator: "/")
    }
}
