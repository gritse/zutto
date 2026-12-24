//
//  Standing+Login.swift
//  ZuttoEngine
//

internal import ZuttoSSH

nonisolated extension Standing {
    /// Where the app stands with a machine, by where the engine is with logging in to
    /// it. A machine that nothing was asked of yet is connecting.
    init(_ login: MachineLogin?) {
        switch login {
        case nil, .waiting, .underWay:
            self = .connecting(.reaching)

        case .loggedIn:
            self = .connected

        // Nothing was asked of the machine, so it failed before the machine was reached.
        case .withoutKey:
            self = .troubled(Trouble(.phoneKeyUnusable, at: .reaching))

        case .failed(let trouble):
            self = Trouble(of: trouble).map(Standing.troubled) ?? .connecting(.reaching)
        }
    }
}
