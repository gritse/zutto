//
//  MobileState+PushLog.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

// What the machines wrote down of why phones were told, asked for by the person.

nonisolated extension MobileState {
    /// Asks each machine whose log the person wants, once it was not asked yet. One that is not
    /// connected, or goes before it answered, is waited for no longer, and asked once it is there
    /// while the log is still shown, again only once if it was asked before.
    mutating func followLogs() -> [MobileEffect] {
        var effects: [MobileEffect] = []

        for (machine, asked) in push.logs {
            let isMissing = asked.log.state == .failed(.notConnected)

            guard isMissing || asked.log.state == .loading else {
                continue
            }

            guard takesChanges(machine) else {
                push.logs[machine]?.log.state = .failed(.notConnected)

                continue
            }

            guard asked.isShown, isMissing || asked.times == 0 else {
                continue
            }

            guard asked.times < PushLogAsked.most else {
                push.logs[machine]?.log.state = .failed(.noAnswer)

                continue
            }

            push.logs[machine]?.log.state = .loading
            push.logs[machine]?.times += 1
            effects.append(.catalog(.send(machine.catalog, .pushLog(id: CatalogOwnID.pushLog, lines: NotificationLog.length))))
        }

        return effects
    }

    mutating func takeLogReply(_ reply: CatalogReply, of machine: CatalogMachine) {
        guard let id = Machine.ID(machine), push.logs[id]?.log.state == .loading else {
            return
        }

        switch reply.status {
        case SessionExitStatus.done:
            push.logs[id]?.log = NotificationLog(state: .loaded, lines: reply.push?.log ?? [])

        case SessionExitStatus.usage:
            push.logs[id]?.log.state = .failed(.tooOld)

        default:
            push.logs[id]?.log.state = .failed(.refused(said: Self.words(of: reply)))
        }
    }
}
