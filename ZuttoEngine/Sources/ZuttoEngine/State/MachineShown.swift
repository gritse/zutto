//
//  MachineShown.swift
//  ZuttoEngine
//

internal import ZuttoSSH

/// What a machine shows, as plain values: everything its object says.
nonisolated struct MachineShown: Equatable, Sendable {
    var name: String
    var host: String
    var port: Int
    var user: String
    var system: MachineSystem
    var standing: Standing
    var hostKey: HostKey?
    var hostKeyQuestion: HostKeyQuestion?
    var changedHostKey: HostKey?
}

nonisolated extension MachineShown {
    init(_ record: MachineRecord, in state: MobileState) {
        let login = state.connections.logins[record.id]

        name = record.name
        host = record.host
        port = record.port
        user = record.user
        system = record.system
        standing = Standing(login)
        hostKey = state.machines.hostKey(at: record.place).map(HostKey.init(line:))

        if let shown = login?.unknownHostKey {
            hostKeyQuestion = HostKeyQuestion(machine: record.id, showing: shown)
        }

        if case .failed(.otherHostKey(let shown, _)) = login {
            changedHostKey = HostKey(line: shown.line)
        }
    }
}
