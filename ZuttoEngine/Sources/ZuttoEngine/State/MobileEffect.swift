//
//  MobileEffect.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// The side effects of the engine: each part's own, carried unchanged.
nonisolated enum MobileEffect: Equatable, Sendable {
    case machines(MachinesEffect)
    case connections(ConnectionsEffect)
    case lists(ListsEffect)

    /// What following a machine's agent asks for, as the shared library says it.
    case catalog(CatalogEffect)

    case presence(PresenceEffect)

    /// What the open tab asks for.
    case tab(TabEffect)

    /// What telling this phone of its machines asks for.
    case push(PushEffect)

    /// Have the machine asked a turn later, once this pass is over (`askNow`): whoever
    /// follows its agent has just said what its try came to, and takes no other
    /// before it is done saying so.
    case askSoon(Machine.ID)
}
