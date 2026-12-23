//
//  RemotesEdit.swift
//  Zutto
//

import Foundation

/// One change the person makes to the list of machines in the window. This says what it
/// means for the machines; `RemoteMachinesText` makes it in the file.
nonisolated enum RemotesEdit: Equatable, Sendable {
    /// A machine after all the others.
    case add(RemoteMachine)

    case change(RemoteMachine.ID, MachineChange)

    case remove(RemoteMachine.ID)

    /// A machine right before or after another: the order of the list is the order the
    /// machines are shown in.
    case move(RemoteMachine.ID, Place)

    nonisolated enum Place: Equatable, Sendable {
        case before(RemoteMachine.ID)
        case after(RemoteMachine.ID)

        /// The machine it is next to.
        var other: RemoteMachine.ID {
            switch self {
            case .before(let other), .after(let other): other
            }
        }

        /// Where that is among things of which the other machine is the one at `index`.
        func target(at index: Int) -> Int {
            switch self {
            case .before: index
            case .after: index + 1
            }
        }
    }

    /// Whether it gives no machine a name that would not be read back as written.
    var isValid: Bool {
        switch self {
        case .add(let machine): Self.isName(machine.name)
        case .change(_, let change): change.name.map(Self.isName) ?? true
        case .remove, .move: true
        }
    }

    private static func isName(_ name: String) -> Bool {
        RemoteMachineList.name(from: name) == name && RemoteMachineList.rejection(ofName: name) == nil
    }

    /// The machines with the change made.
    ///
    /// - Throws: `unwritable` when there is no machine it is about, or another has the
    ///   name it gives.
    func machines(from machines: [RemoteMachine]) throws(RemoteMachinesError) -> [RemoteMachine] {
        var machines = machines

        switch self {
        case .add(let machine):
            try Self.checkIsFree(machine.name, in: machines)
            machines.append(machine)

        case .change(let id, let change):
            let index = try Self.index(of: id, in: machines)

            if let name = change.name, name != id {
                try Self.checkIsFree(name, in: machines)
            }

            machines[index] = machines[index].changed(by: change)

        case .remove(let id):
            machines.remove(at: try Self.index(of: id, in: machines))

        case .move(let id, let place):
            machines.move(try Self.index(of: id, in: machines), to: place.target(at: try Self.index(of: place.other, in: machines)))
        }

        return machines
    }

    private static func index(of id: RemoteMachine.ID, in machines: [RemoteMachine]) throws(RemoteMachinesError) -> Int {
        guard let index = machines.firstIndex(where: { $0.id == id }) else {
            throw .unwritable(reason: String(localized: "It has no machine named “\(id)” any more."))
        }

        return index
    }

    private static func checkIsFree(_ name: String, in machines: [RemoteMachine]) throws(RemoteMachinesError) {
        guard !machines.contains(where: { $0.name == name }) else {
            throw .unwritable(reason: String(localized: "It has a machine named “\(name)” already."))
        }
    }
}

nonisolated extension Array {
    /// Moves an element before the one that is at `target` now, or to the end.
    mutating func move(_ index: Int, to target: Int) {
        let element = remove(at: index)

        insert(element, at: target > index ? target - 1 : target)
    }
}
