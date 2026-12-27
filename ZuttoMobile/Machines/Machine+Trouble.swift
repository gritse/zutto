//
//  Machine+Trouble.swift
//  Zutto
//

import ZuttoEngine

extension Machine {
    /// What keeps it from being connected, if anything does.
    var trouble: Trouble? {
        guard case .troubled(let trouble) = standing else {
            return nil
        }

        return trouble
    }
}
