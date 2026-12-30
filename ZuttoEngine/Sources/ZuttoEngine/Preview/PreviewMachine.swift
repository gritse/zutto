//
//  PreviewMachine.swift
//  ZuttoEngine
//

/// A machine of a made-up store, from values: `ZuttoStore.preview([PreviewMachine("Workshop", items: […])])`.
///
/// Where the store stands with it is reached, not set: the played machine does what brings a real one there, as
/// refusing this phone's key for `.troubled(Trouble(.loginRefused))`, and the engine says what it makes of that. So
/// a trouble's `stage`, `remedy`, `isTriedAgain` and `said` are the engine's own for that kind. Two standings cannot be reached,
/// as the engine never says them: `.connecting(.hostKey)` and `.connecting(.login)` show `.connecting(.reaching)`.
/// And a Linux machine never says `.agentNotRunning`, which is a Mac's: it shows `.agentFailed`.
public nonisolated struct PreviewMachine: Sendable {
    let name: String
    let system: MachineSystem
    let standing: Standing
    let endsAtLogout: Bool
    let items: [PreviewItem]?

    /// What its Zutto answers when it is to tell this phone what happens there.
    var telling = PreviewTelling.tells

    /// - Parameters:
    ///   - name: What the machine is called. Its host and user are made up from it.
    ///   - standing: Where the store is to stand with it.
    ///   - endsAtLogout: Whether its Zutto says that its sessions end when the person logs out there.
    ///   - items: Its list; `nil` for a machine whose list was never known, as one that was never reached. A
    ///     connected machine has a list, so `nil` is an empty one there. A machine that is not connected shows
    ///     the list it is given as the one it had.
    public init(
        _ name: String,
        system: MachineSystem = .linux,
        standing: Standing = .connected,
        endsAtLogout: Bool = false,
        items: [PreviewItem]? = []
    ) {
        self.name = name
        self.system = system
        self.standing = standing
        self.endsAtLogout = endsAtLogout
        self.items = items
    }
}
