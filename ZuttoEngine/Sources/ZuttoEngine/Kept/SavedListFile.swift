//
//  SavedListFile.swift
//  ZuttoEngine
//

internal import ZuttoProtocol

/// `list-<the machine's id>.json`: what a machine's agent told last. The catalog is
/// written as an agent writes its own, and sessions are named by their ids.
///
///     {"catalog":{…},"claude":["8F3A…"],"directories":{"8F3A…":"/srv"},"format":1,"titles":{"8F3A…":"make"}}
nonisolated struct SavedListFile: Codable, Equatable, Sendable {
    var format = KeptFormat.current
    var catalog: Catalog
    var claude: [String]
    var directories: [String: String]
    var titles: [String: String]

    init(_ list: SavedList) {
        catalog = list.catalog
        claude = list.claude
        directories = list.directories
        titles = list.titles
    }

    var list: SavedList {
        SavedList(catalog: catalog, titles: titles, directories: directories, claude: claude)
    }
}
