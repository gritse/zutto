//
//  CatalogMachine+Phone.swift
//  ZuttoEngine
//

internal import ZuttoClient

nonisolated extension Machine.ID {
    /// The machine as the shared library names it: by this id, never by a name or a
    /// host, which it writes to the log.
    var catalog: CatalogMachine {
        .machine(rawValue)
    }

    /// The machine the shared library names. `nil` for this Mac, which a phone is
    /// not.
    init?(_ machine: CatalogMachine) {
        guard let name = machine.remoteName else {
            return nil
        }

        self.init(rawValue: name)
    }
}
