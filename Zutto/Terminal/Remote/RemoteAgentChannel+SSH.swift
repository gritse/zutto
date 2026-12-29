//
//  RemoteAgentChannel+SSH.swift
//  Zutto
//

import ZuttoRelay

extension RemoteAgentChannel {
    /// The connection to the agent of a machine in the list as the Mac reaches it,
    /// through the system's `ssh` over the machine's shared connection.
    ///
    /// - Parameters:
    ///   - ssh: What runs `ssh`.
    ///   - connections: What keeps the shared connection to each machine.
    ///   - commands: The argument lists for the machine.
    convenience init(
        machine: RemoteMachine,
        ssh: any SSHRunning,
        connections: any RemoteConnecting,
        commands: SSHCommandLine,
        build: SessionBuild,
        helloLimit: Duration = .seconds(60),
        endLimit: Duration = .seconds(2)
    ) {
        self.init(
            name: machine.name,
            kind: machine.kind,
            connection: SSHMachineConnection(machine: machine, ssh: ssh, connections: connections, commands: commands),
            build: build,
            helloLimit: helloLimit,
            endLimit: endLimit,
            endsAtOnceWhenGivenUp: true
        )
    }
}
