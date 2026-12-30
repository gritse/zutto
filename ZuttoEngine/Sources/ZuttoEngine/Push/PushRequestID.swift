//
//  PushRequestID.swift
//  ZuttoEngine
//

/// The ids of what the phone asks an agent about its messages. What a person asks for counts up
/// from 1 (`MachineCatalog.asked`); what an app asks by itself has an id below that, and none
/// may take another's: a reply taken for another's leaves its own request waiting, and a
/// request that waits too long has a good connection given up.
///
/// Taken are 0 (whether somebody is at the Mac), -1 (the heartbeat) and -2 (the Mac's
/// settings), and from -3 down a look at a connection after a sleep may take one after the
/// other. **Where those looks are in, these three belong into the one list with them, and the
/// looks have to begin below them, at -100.**
nonisolated enum PushRequestID {
    static let subscribe = -4
    static let unsubscribe = -5
    static let test = -6

    static func isOne(_ id: Int) -> Bool {
        (test...subscribe).contains(id)
    }
}
