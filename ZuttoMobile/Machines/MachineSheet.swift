//
//  MachineSheet.swift
//  Zutto
//

import ZuttoEngine

/// The sheet over the app's first screen: a new machine, or one of the list.
enum MachineSheet: Identifiable {
    case add

    /// How connecting to it goes.
    case open(Machine)

    /// Its form.
    case edit(Machine)

    var id: String {
        switch self {
        case .add: "add"
        case .open(let machine): "open " + machine.id.rawValue
        case .edit(let machine): "edit " + machine.id.rawValue
        }
    }
}
