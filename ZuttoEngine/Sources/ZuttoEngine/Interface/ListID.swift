//
//  ListID.swift
//  ZuttoEngine
//

/// What the id of a workspace, a folder and a tab is made of: the machine, and the id its Zutto has for the thing.
/// Two machines cloned from one disk have the same ids for their tabs, so an id names its machine too. As a text the
/// two stand with a slash between, which no machine's id has.
nonisolated struct ListID: Hashable, Sendable {
    let machine: Machine.ID

    /// The id in the machine's catalog.
    let inCatalog: String

    var rawValue: String {
        machine.rawValue + "/" + inCatalog
    }

    init(machine: Machine.ID, inCatalog: String) {
        self.machine = machine
        self.inCatalog = inCatalog
    }

    init?(rawValue: String) {
        guard let slash = rawValue.firstIndex(of: "/") else {
            return nil
        }

        machine = Machine.ID(rawValue: String(rawValue[..<slash]))
        inCatalog = String(rawValue[rawValue.index(after: slash)...])
    }
}
