//
//  Machine+Logout.swift
//  Zutto
//

import ZuttoEngine

extension Machine {
    /// Whether its header says that its tabs end when the person logs out there, as the Mac's does: once it said so,
    /// and while nothing else is wrong with it. It says so on while it is connected to again, as at each return to the
    /// app.
    var warnsOfLogout: Bool {
        endsAtLogout && trouble == nil
    }
}
