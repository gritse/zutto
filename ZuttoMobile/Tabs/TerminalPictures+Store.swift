//
//  TerminalPictures+Store.swift
//  Zutto
//

import ZuttoEngine
import ZuttoTerminal

extension TerminalPictures {
    /// Removes the pictures of what is gone. While the list of machines cannot be read, no
    /// machine is gone that is not shown.
    func tidy(in store: ZuttoStore) async {
        if store.knowsItsMachines {
            await tidy(for: store.machines)
        }
    }
}
