//
//  MobileState+SavedLists.swift
//  ZuttoEngine
//

internal import ZuttoClient

// The machines' lists as this phone keeps them between two runs (`SavedList`).

nonisolated extension MobileState {
    /// Reads the lists of the machines that were just read.
    func readSavedLists() -> [MobileEffect] {
        let unread = machines.saved.map(\.id).filter { savedLists[$0] == nil }

        return unread.isEmpty ? [] : [.lists(.read(unread))]
    }

    /// Takes the lists that were read, of the machines that are still there.
    mutating func take(_ lists: [Machine.ID: SavedList]) {
        for (id, list) in lists where machines.record(id) != nil && savedLists[id] == nil {
            savedLists[id] = list
        }
    }

    /// Keeps the list of a machine as its agent told it by now, if it is another than
    /// the one that is kept. Nothing is kept of a machine that is only being tried.
    mutating func saveList(of id: Machine.ID) -> [MobileEffect] {
        guard machines.record(id) != nil, machines.tried != id,
              let known = catalog?.machines[id.catalog],
              let list = SavedList(known, directories: directories[id] ?? [:]),
              list != savedLists[id] else {
            return []
        }

        savedLists[id] = list

        return [.lists(.write(id, list))]
    }

    /// Forgets the list of a machine that went, or that is reached otherwise and may
    /// be another now.
    mutating func forgetSavedList(of id: Machine.ID) -> [MobileEffect] {
        savedLists[id] = nil

        return [.lists(.remove(id))]
    }
}
