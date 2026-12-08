//
//  EndingEverything.swift
//  Hangar
//

import HangarRelay

/// Where "End All Sessions and Quit" is: one step after the other, each waiting for
/// what the one before asked (`WorkspacesState+EndingEverything`).
nonisolated enum EndingEverything: Equatable, Sendable {
    /// Looking for the holders older Hangars left, before the question.
    case findingLeftovers

    /// The question is open; these holders were found left behind.
    case asking(leftovers: [HolderProcess])

    /// This Mac's agent was asked to end every session (`end` with `all`, this id),
    /// and its answer is awaited: it comes once every holder is gone. The holders
    /// left behind that the person agreed to end are ended after it.
    case endingSessions(request: Int, leftovers: [HolderProcess])

    /// The launch agents are being booted out, the login jobs taken away and the
    /// holders left behind ended; the app quits after it.
    case endingTheRest
}
