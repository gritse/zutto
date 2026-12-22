//
//  Catalog+Items.swift
//  Zutto
//

// The workspaces and the folders of a catalog as one list (`CatalogItem`): where an item
// is among its siblings, how it is put there, and how the list is made of what a file or
// a snapshot has. The agent and every subscriber do each the same way, so that they have
// the same order.

public nonisolated extension Catalog {
    /// The workspaces and the folders with this parent, or of the top level for `nil`, in
    /// their order: what the `index` of a request and of an event counts.
    func siblings(in parent: String?) -> [CatalogItem] {
        items.filter { $0.parent == parent }
    }
}

nonisolated extension Catalog {
    /// Puts an item at a place among its siblings, the end for `nil`, and says which place
    /// it got.
    mutating func insert(_ item: CatalogItem, at index: Int?) -> Int {
        let siblings = items.indices.filter { items[$0].parent == item.parent }
        let (place, position) = Self.place(index, among: siblings, of: items.count)

        items.insert(item, at: position)

        return place
    }

    /// Takes an item out and puts it at a place among the siblings it has with the parent
    /// it says now, and says which place it got: `nil` when it is there already, and then
    /// it stays where it is among all items, too.
    mutating func move(_ item: CatalogItem, to index: Int) -> Int? {
        guard let position = position(of: item) else {
            return nil
        }

        let parent = items[position].parent
        let before = items[..<position].filter { $0.parent == parent }.count
        var moved = self

        moved.items.remove(at: position)

        let place = moved.insert(item, at: index)

        guard place != before || item.parent != parent else {
            return nil
        }

        self = moved

        return place
    }

    /// Puts an item in place of what the catalog has of its kind and id.
    mutating func replace(_ item: CatalogItem) {
        if let position = position(of: item) {
            items[position] = item
        }
    }

    /// Takes away what the catalog has of an item's kind and id.
    mutating func remove(_ item: CatalogItem) {
        items.removeAll { $0.id == item.id && ($0.folder == nil) == (item.folder == nil) }
    }

    /// Where in the whole list the item of this one's kind and id is.
    func position(of item: CatalogItem) -> Int? {
        items.firstIndex { $0.id == item.id && ($0.folder == nil) == (item.folder == nil) }
    }

    /// Workspaces and folders as one list, whatever a file has, with nothing left out:
    ///
    /// - without an order the workspaces come first and then the folders, as Zutto showed
    ///   them before there was one;
    /// - what the order does not name comes last, and what it names twice, or is not there,
    ///   counts the first time or not at all;
    /// - what is in a folder that is not there is at the top level, and so is the first
    ///   folder, in the order, of those that are in each other in a circle.
    static func arranged(_ workspaces: [CatalogWorkspace], _ folders: [CatalogFolder], order: [String]?) -> [CatalogItem] {
        let places = Dictionary((order ?? []).enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let known = Set(folders.map(\.id))

        var parents = Dictionary(folders.map { ($0.id, $0.folder) }, uniquingKeysWith: { first, _ in first })
            .compactMapValues { $0 }

        var items = (workspaces.map(CatalogItem.workspace) + folders.map(CatalogItem.folder))
            .enumerated()
            .sorted { (places[$0.element.id] ?? .max, $0.offset) < (places[$1.element.id] ?? .max, $1.offset) }
            .map(\.element)

        for index in items.indices {
            guard let parent = items[index].parent else {
                continue
            }

            let isFolder = items[index].folder != nil

            guard !known.contains(parent) || (isFolder && leadsBack(items[index].id, parents)) else {
                continue
            }

            items[index].parent = nil

            if isFolder {
                parents[items[index].id] = nil
            }
        }

        return items
    }

    /// Whether a folder's parents lead back to it.
    private static func leadsBack(_ folder: String, _ parents: [String: String]) -> Bool {
        var seen: Set<String> = []
        var next = parents[folder]

        while let parent = next, parent != folder, seen.insert(parent).inserted {
            next = parents[parent]
        }

        return next == folder
    }
}
