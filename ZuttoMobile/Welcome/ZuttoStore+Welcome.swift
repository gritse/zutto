//
//  ZuttoStore+Welcome.swift
//  Zutto
//

import ZuttoEngine

extension ZuttoStore {
    /// Whether the app has no machine to show. A list that is there and could not be
    /// read is no empty one: nobody is welcomed whose machines are only out of reach.
    var showsWelcome: Bool {
        switch storage {
        case .ready, .notSaved:
            machines.isEmpty

        case .notReadableNow, .unreadable:
            false
        }
    }
}
