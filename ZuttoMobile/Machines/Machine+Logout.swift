//
//  Machine+Logout.swift
//  Zutto
//

import ZuttoEngine

extension Machine {
    /// Whether its header says that its tabs end when the person logs out there, as the Mac's does: once it is
    /// connected, and nothing else is wrong with it.
    var warnsOfLogout: Bool {
        endsAtLogout && standing == .connected
    }
}
