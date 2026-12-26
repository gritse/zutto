//
//  MachineSheet.swift
//  Zutto
//

import ZuttoEngine

/// The sheet over the app's first screen: a new machine, or one of the list.
enum MachineSheet: Identifiable {
    case add
    case open(Machine)

    var id: Machine.ID? {
        switch self {
        case .add: nil
        case .open(let machine): machine.id
        }
    }
}
