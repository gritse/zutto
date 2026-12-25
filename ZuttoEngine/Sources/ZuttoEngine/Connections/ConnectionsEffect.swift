//
//  ConnectionsEffect.swift
//  ZuttoEngine
//

/// Side effects of keeping the machines' connections. The store tells their owner
/// three things: whether the app is there, a machine's record, and the person's
/// go-ahead. It never makes or ends a link itself, and asks for none: whoever follows
/// a machine's agent asks for its connection, as everyone does
/// (`MachineConnection`), when the state says that the machine may be asked
/// (`ConnectionsAsking`).
nonisolated enum ConnectionsEffect: Equatable, Sendable {
    /// Keep a connection for a machine, as its record says it now. Nothing is asked
    /// of the machine for that.
    case keep(ConnectionRequest)

    /// The machine went, or is reached elsewhere or as somebody else now: its
    /// connection with this number is over. A try under way is given up and a link is
    /// closed at once, and whoever still asks for it is told so.
    case end(connection: Int)

    /// The person's go-ahead: the trouble the connection kept is let go of. Whoever
    /// follows the machine's agent is told to try in the same pass.
    case goAhead(connection: Int)

    /// Ask the machine once although its connection keeps a trouble, as a return to
    /// the app does for a login the machine refused: the one try the engine begins
    /// itself. The trouble stays kept until the machine answers: a try that comes to
    /// nothing lets nothing go. Whoever follows the machine's agent is told to try in
    /// the same pass, and waits for this try.
    case askAgain(connection: Int)

    /// The machine is held back until this moment, or no more: before it, whoever
    /// asks for the connection through `MachineConnection` is told so at once and no
    /// network is touched. Told whenever what the state says of it changes
    /// (`ConnectionRecord.heldBackUntil`), before anything else of the same pass. When
    /// the moment comes with the app in front, the connection says so (`pauseOver`).
    case holdBack(connection: Int, until: ContinuousClock.Instant?)

    /// Have a link that is there proven, as when the network changed under it.
    case prove(connection: Int)

    /// The app is in front. Told before anything is asked for.
    case there

    /// The app was left: from now on whoever asks for a connection is told so at
    /// once and nothing is made, and every link is taken out, to be closed by
    /// `closeLinks`. A try under way goes on until then.
    case away

    /// Close the links that were taken out, each once what its programs were sent
    /// has left and those that were closed here said how they ended, and wait for
    /// the tries that were under way, a link of which is closed too: all of it
    /// within `ConnectionTimes.leaving`, after which a try that has not answered is
    /// given up. `linksClosed` answers when nothing is left.
    case closeLinks

    /// The same at once, as the system says that the app's time ends.
    case closeLinksNow
}
