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

    /// Its list, or `nil` until its agent ever told one.
    var list: ListShown?

    /// Whether that list is the one of an earlier run, which this phone kept.
    var isListFromBefore = false

    /// Whether a change can be asked of it now, which its workspaces and tabs say too.
    var takesChanges = false

    /// The machine listed before it that shows the same catalog, which is decided
    /// among all machines, after each was made.
    var sameAs: Machine.ID?

    /// Whether its tabs are in the store's sums: its list is known in this run, and
    /// it is connected or only being connected to. So the sums stay as they are
    /// while the app is left and comes back, and through an agent's update, and a
    /// machine that is in trouble drops out of them until it is connected again.
    var isCounted: Bool {
        guard list != nil, !isListFromBefore else {
            return false
        }

        switch standing {
        case .connected, .connecting, .updating: return true
        case .troubled: return false
        }
    }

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

        let takes = state.takesChanges(record.id)

        takesChanges = takes
        list = catalog.flatMap {
            ListShown(
                $0,
                of: record.id,
                called: record.name,
                directories: state.directories[record.id] ?? [:],
                seen: state.seen[state.seenKey(of: record.id)] ?? [:],
                takesChanges: takes
            )
        }

        if list == nil, let saved = state.savedLists[record.id], let told = saved.asTold {
            list = ListShown(told, of: record.id, called: record.name, directories: saved.directories)
            isListFromBefore = list != nil
        }

        hostKey = state.machines.hostKey(at: record.place).map(HostKey.init(line:))
        self.connection = ConnectionShown(connection, isThere: state.isThere)

        if let shown = phase?.unknownHostKey {
            hostKeyQuestion = HostKeyQuestion(machine: record.id, showing: shown)
        }

        if case .otherHostKey(let shown, _) = connection?.otherHostKey {
            changedHostKey = HostKey(line: shown.line)
        }
    }
}
