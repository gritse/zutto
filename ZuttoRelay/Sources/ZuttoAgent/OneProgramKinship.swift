//
//  OneProgramKinship.swift
//  Zutto Agent
//

import ZuttoRelay

/// The kinship of `zutto-session`'s holders: one program, which has no copies. Every
/// holder the system lists in the sessions' folder is the agent's, whatever path it
/// was started from: a holder started from the program's file before an update
/// replaced it says the path it had, and one started from a copy of the file is the
/// same program too.
nonisolated struct OneProgramKinship: HolderKinship {
    func isOwn(_ holder: HolderProcess) -> Bool {
        true
    }

    func copy(of holder: HolderProcess) -> String? {
        nil
    }
}
