//
//  MachineShown.swift
//  ZuttoEngine
//

internal import ZuttoClient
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
    var agentVersion: String?
    var endsAtLogout = false

    /// Its connection, for the engine's test app.
    var connection: ConnectionShown
}

nonisolated extension MachineShown {
    init(_ record: MachineRecord, in state: MobileState) {
        let connection = state.connections.records[record.id]
        let catalog = state.catalog?.machines[record.id.catalog]
        let phase = connection?.phase

        name = record.name
        host = record.host
        port = record.port
        user = record.user
        system = record.system
        standing = Standing(connection: connection, catalog: catalog)
        agentVersion = catalog?.greeting?.version
        endsAtLogout = catalog?.greeting?.endsAtLogout == true
        hostKey = state.machines.hostKey(at: record.place).map(HostKey.init(line:))
        self.connection = ConnectionShown(connection, isThere: state.isThere)

        if let shown = phase?.unknownHostKey {
            hostKeyQuestion = HostKeyQuestion(machine: record.id, showing: shown)
        }

        if case .failed(.otherHostKey(let shown, _)) = phase {
            changedHostKey = HostKey(line: shown.line)
        }
    }
}
