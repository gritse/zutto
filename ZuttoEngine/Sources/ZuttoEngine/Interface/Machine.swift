//
//  Machine.swift
//  ZuttoEngine
//

public import Observation

/// A machine the person added, and what is known of it. One object for one id in the
/// whole run; one that was removed keeps its last values and changes no more.
@MainActor @Observable
public final class Machine: Identifiable {
    /// Made on this phone, once; it stays through every edit.
    public nonisolated let id: ID

    public internal(set) var name: String
    public internal(set) var host: String
    public internal(set) var port: Int
    public internal(set) var user: String
    public internal(set) var system: MachineSystem

    /// Where it stands with the machine: one value, for a header.
    public internal(set) var standing: Standing

    /// The host key that is trusted.
    public internal(set) var hostKey: HostKey?

    /// The key it shows and nobody trusted yet: show it, and hand it to `trust(_:)`.
    public internal(set) var hostKeyQuestion: HostKeyQuestion?

    /// Another key than the trusted one, which it shows now. Nothing trusts it; a
    /// machine that was set up anew is removed and added.
    public internal(set) var changedHostKey: HostKey?

    /// The version of Zutto there, once it said it: `nil` before it ever answered, and for one that says none.
    public internal(set) var agentVersion: String?

    /// Sessions there end when the person logs out of the machine, which this phone does at every leaving: worth a
    /// warning. Zutto there says so when it answers; `false` before.
    public internal(set) var endsAtLogout: Bool

    /// Its connection as the engine's test app shows it. No screen of an app reads
    /// it.
    var connectionShown: ConnectionShown

    init(id: ID, showing shown: MachineShown) {
        self.id = id
        name = shown.name
        host = shown.host
        port = shown.port
        user = shown.user
        system = shown.system
        standing = shown.standing
        hostKey = shown.hostKey
        hostKeyQuestion = shown.hostKeyQuestion
        changedHostKey = shown.changedHostKey
        agentVersion = shown.agentVersion
        endsAtLogout = shown.endsAtLogout
        connectionShown = shown.connection
    }
}
