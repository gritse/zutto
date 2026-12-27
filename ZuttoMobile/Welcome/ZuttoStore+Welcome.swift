//
//  ZuttoStore+Welcome.swift
//  Zutto
//

import ZuttoEngine

extension ZuttoStore {
    /// Whether the app has no machine to show. A list that is there and could not be
    /// read is no empty one: nobody is welcomed whose machines are only out of reach.
    var showsWelcome: Bool {
        knowsItsMachines && machines.isEmpty
    }

    /// Whether the machines it shows are all there are. Those of a list that could not be
    /// read are none, and what is kept of them stays.
    var knowsItsMachines: Bool {
        switch storage {
        case .ready, .notSaved: true
        case .notReadableNow, .unreadable: false
        }
    }
}
