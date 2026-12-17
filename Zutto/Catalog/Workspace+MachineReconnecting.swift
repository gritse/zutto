//
//  Workspace+MachineReconnecting.swift
//  Zutto
//

nonisolated extension Workspace {
    /// A Mac's tab whose connection to its holder ended without a word from the
    /// session, over `ssh`: the network went, or the connection it rode was ended.
    /// That is no loss: the holder is taken to run on, and the tab waits to attach
    /// again, its last screen dimmed and taking no typing (`reconnecting`), a moment
    /// from now, which attaches it only while its Mac is reached, and otherwise once
    /// it is. One that had no view waits to be shown again (`unattached`), and one
    /// that waits already stays as it is. A tab still attaching that is not reached
    /// waits as well, a limited number of times in a row (`TabRelay.attachTriesAtMost`),
    /// and is `lost` after that. `nil` for what is no such end.
    mutating func reconnectLater(tabAt index: Int, after loss: SessionLoss) -> [TabsEffect]? {
        guard let relay = tabs[index].relay else {
            return nil
        }

        let id = tabs[index].id

        switch (relay.phase, loss) {
        case (.reconnecting, _):
            return []

        case (.attached, .connectionLost):
            tabs[index].relay?.phase = .reconnecting(hasView: true)

            return [.refuseTyping(id), .reattachLater(id)]

        case (.detached, .connectionLost):
            tabs[index].relay?.phase = .unattached

            return [.letGoOfSession(id)]

        case (.rejoining, .connectionLost), (.rejoining, .couldNotReach):
            guard relay.attachTries < TabRelay.attachTriesAtMost else {
                return nil
            }

            tabs[index].relay?.phase = .reconnecting(hasView: false)
            tabs[index].relay?.attachTries += 1

            return [.reattachLater(id)]

        default:
            return nil
        }
    }
}
