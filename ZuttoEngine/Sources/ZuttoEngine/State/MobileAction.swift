//
//  MobileAction.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// Everything that can change what the engine knows.
nonisolated enum MobileAction: Equatable, Sendable {
    /// The store was made: what is kept is read. Nothing is asked of a machine yet.
    case launched

    /// The app is in front, at this moment. The first time, and each time it was left
    /// before, the machines' connections are asked for; each time, what the phone did
    /// not hand out before, as while it was locked, is read again. An app that only
    /// was inactive meanwhile left nothing, and nothing connects for it.
    case becameActive(at: ContinuousClock.Instant)

    /// The app is no more in front, though it may be in sight and come back: nothing is let go
    /// of. The machines' agents hear it.
    case resignedActive

    /// The app went to the background: it is left, and lets go of every connection.
    case enteredBackground

    /// The system says that the time it gave the app after it was left runs out.
    case backgroundTimeEnds

    /// The phone's network changed, at this moment.
    case networkChanged(at: ContinuousClock.Instant)

    case machines(MachinesAction)
    case connections(ConnectionsAction)

    /// What this phone kept of the machines' lists in an earlier run was read.
    case savedListsRead([Machine.ID: SavedList])

    /// What following a machine's agent came to, as the shared library says it.
    case catalog(CatalogAction)

    /// What the surfaces, the person and the open tab's session say.
    case tab(TabAction)

    /// What telling this phone of its machines came to.
    case push(PushAction)

    /// What the person asks to change on a machine.
    case change(ChangeAction)

    /// A screen holds the lists as they are, or lets them go.
    case holdLists(Bool)

    /// A machine whose try is owed may be asked for it, at this moment: sent a turn
    /// after the pass that found it owed (`MobileEffect.askSoon`).
    case askNow(Machine.ID, at: ContinuousClock.Instant)

    /// Whoever follows a machine's agent asked for the machine's connection and was
    /// told to stand by, for this: no trouble of the machine's, so the shared
    /// library's part of the state is not told of it. The try is owed.
    case stoodBy(Machine.ID, StandBy)
}
