//
//  TestCatalog.swift
//  ZuttoMobileUITests
//

import Foundation

/// What the test machine's agent has, as it answers `list`: the workspaces and the folders,
/// in the order the app's list shows them.
nonisolated struct TestCatalog: Decodable {
    struct Item: Decodable {
        let id: String
        let name: String?

        /// The folder it is in; `nil` at the top level.
        let folder: String?
    }

    let id: Int

    /// It grows by one with each change.
    let revision: Int

    let workspaces: [Item]

    private let folders: [Item]?
    private let order: [String]?

    /// The names of the workspaces and folders in a folder, in their order; of those at the
    /// top level without one.
    func names(in folder: String? = nil) -> [String] {
        let items = workspaces + (folders ?? [])
        let order = order ?? workspaces.map(\.id)

        return order
            .compactMap { id in items.first { $0.id == id } }
            .filter { $0.folder == folder }
            .compactMap(\.name)
    }

    /// The ids of everything in it.
    var ids: (workspaces: [String], folders: [String]) {
        (workspaces.map(\.id), (folders ?? []).map(\.id))
    }
}
