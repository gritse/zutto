//
//  RecentDirectoryItem+Samples.swift
//  Zutto
//

// Ready-made items for previews.

nonisolated extension [RecentDirectoryItem] {
    static var samples: [RecentDirectoryItem] {
        let directories = [
            RecentDirectory(path: "/Users/me/work"),
            RecentDirectory(path: "/Users/me/infra"),
            RecentDirectory(machine: "Playground", path: "/srv/api"),
        ]

        return zip(directories, RecentDirectoryItem.titles(of: directories)).map {
            RecentDirectoryItem(directory: $0, title: $1, isEnabled: $0.machine == nil)
        }
    }
}
