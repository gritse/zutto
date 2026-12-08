//
//  RemoteServices.swift
//  Hangar
//

/// What reaches the machines in the list, made in one place with one `ssh`
/// (`AppDelegate.makeRemote`).
struct RemoteServices {
    /// What starts and finds the sessions of tabs there.
    let launcher: any RemoteSessionLaunching

    /// What keeps the shared connection to each machine.
    let connections: any RemoteConnecting

    /// Makes the connection to a Mac's agent.
    let agent: (RemoteMachine) -> any AgentConnecting
}
