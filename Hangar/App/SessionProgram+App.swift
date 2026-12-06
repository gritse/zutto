//
//  SessionProgram+App.swift
//  Hangar
//

import Foundation
import HangarRelay

// Hangar Agent inside this app as the program of a session on this Mac.

extension SessionProgram {
    /// Hangar Agent's program in this app's bundle, asked with `session` before the
    /// command (`DaemonProgram`): what the app starts a session with itself, when
    /// the daemon cannot.
    nonisolated static var agentInThisApp: SessionProgram {
        DaemonProgram.session(executable: DaemonProgram.executable(inBundle: Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp))
    }
}
