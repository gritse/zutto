//
//  CatalogOrderModel.swift
//  ZuttoRelayTests
//

@testable import ZuttoRelay

/// The order of a catalog's workspaces and folders as plain lists of ids, one for the top
/// level (`nil`) and one for each folder, and what the requests mean on them, written
/// apart from the agent's code: what is moved is taken out, and then put at its index in
/// the list it goes to.
struct CatalogOrderModel: Equatable {
    private var lists: [String?: [String]] = [nil: []]

    init() {}

    init(_ catalog: Catalog) {
        for parent in [nil] + catalog.folders.map(\.id) {
            lists[parent] = catalog.items.filter { $0.parent == parent }.map(\.id)
        }
    }

    /// Applies a request about a workspace or a folder that is there, or a new one, and
    /// says whether it can be: not a folder that would be inside itself.
    mutating func apply(_ request: CatalogRequest) -> Bool {
        guard let id = request.workspace ?? request.folder else {
            return false
        }

        let isFolder = request.workspace == nil
        let named = isFolder ? request.parent : request.folder

        switch request.ask {
        case CatalogRequest.createWord:
            put(id, into: named, at: request.index)

            if isFolder {
                lists[id] = []
            }

        case CatalogRequest.closeWord:
            let inside = lists.removeValue(forKey: id) ?? []

            for (parent, list) in lists {
                lists[parent] = list.flatMap { $0 == id ? inside : [$0] }
            }

        case CatalogRequest.moveWord:
            let own = lists.first { $0.value.contains(id) }?.key
            let target = named.map { $0.isEmpty ? nil : $0 } ?? own

            guard !isInside(target, id) else {
                return false
            }

            lists = lists.mapValues { $0.filter { $0 != id } }
            put(id, into: target, at: request.index)

        default:
            break
        }

        return true
    }

    private mutating func put(_ id: String, into parent: String?, at index: Int?) {
        var list = lists[parent] ?? []

        list.insert(id, at: min(max(index ?? list.count, 0), list.count))
        lists[parent] = list
    }

    /// Whether a folder is another one, or somewhere in it.
    private func isInside(_ folder: String?, _ other: String) -> Bool {
        folder == other || (lists[other] ?? []).contains { lists[$0] != nil && isInside(folder, $0) }
    }
}
