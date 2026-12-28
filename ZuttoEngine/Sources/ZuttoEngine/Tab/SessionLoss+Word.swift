//
//  SessionLoss+Word.swift
//  ZuttoEngine
//

internal import ZuttoClient

nonisolated extension SessionLoss {
    /// Whether the session, or the machine for it, spoke last: it ended, was taken,
    /// refused, or is not there. What the session printed after something was typed
    /// then says that it arrived. A connection that went without such a word says
    /// nothing of what was typed a moment before. Every case is named, so that the
    /// compiler asks for a new one.
    var isTheSessionsWord: Bool {
        switch self {
        case .sessionEnded, .replaced, .unreachable, .protocolError, .olderVersion, .otherVersion, .couldNotStart: true
        case .connectionLost, .noAnswer, .couldNotReach: false
        }
    }
}
