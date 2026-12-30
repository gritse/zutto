//
//  MachineSheet.swift
//  Zutto
//

import ZuttoEngine

/// The sheet over the app's first screen: a new machine, one of the list, what its
/// machines tell this phone, or what this app is.
enum MachineSheet: Identifiable {
    /// The form of a new machine, with what is in it already.
    case add(MachineDraft)

    /// How connecting to it goes.
    case open(Machine)

    /// Its form.
    case edit(Machine)

    case notifications
    case about

    var isNew: Bool {
        if case .add = self {
            true
        } else {
            false
        }
    }

    var id: String {
        switch self {
        case .add: "add"
        case .open(let machine): "open " + machine.id.rawValue
        case .edit(let machine): "edit " + machine.id.rawValue
        case .notifications: "notifications"
        case .about: "about"
        }
    }
}
