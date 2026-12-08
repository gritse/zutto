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

    /// These launch agents of this build's agents are still loaded, or the system
    /// did not say (`nil`): the window says so, and does not quit.
    case failed(left: [String]?)

    /// Whether the person said yes and the sessions are being ended, or were: this
    /// Mac's catalog is asked for nothing new from then on.
    var isPastAsking: Bool {
        switch self {
        case .endingSessions, .endingTheRest, .failed: true
        case .findingLeftovers, .asking: false
        }
    }

    /// Whether the sessions are being ended, or what is left of the agent: a quit
    /// that is not the Mac's own waits.
    var isUnderWay: Bool {
        switch self {
        case .endingSessions, .endingTheRest: true
        case .findingLeftovers, .asking, .failed: false
        }
    }

    /// What becomes of the question once the closing took an action: a no, a Mac
    /// that logs out, or a check whose answer was dropped, as another question was
    /// open, ends it; otherwise it stays as it is.
    func after(_ action: ClosingAction, closing: ClosingState) -> EndingEverything? {
        guard case .asking = self else {
            return self
        }

        if action == .cancelled || closing.isQuitting {
            return nil
        }

        if case .runningProcessesChecked(let target, _) = action, target.isEverything, closing.confirmation?.target != target {
            return nil
        }

        return self
    }
}
