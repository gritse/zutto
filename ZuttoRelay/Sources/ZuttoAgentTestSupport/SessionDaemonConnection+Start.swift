//
//  SessionDaemonConnection+Start.swift
//  ZuttoTests
//

import Foundation
@testable import ZuttoAgent
@testable import ZuttoRelay

// The per-build socket's `start`, asked as an app before the catalog asked it: the
// app no longer asks it, and the tests ask it to see the frozen word answered.

extension SessionDaemonConnection {
    /// Asks the daemon to start a session on a socket, and returns its process, or
    /// throws the refusal.
    func start(socket: String) async throws(DaemonAskError) -> pid_t {
        let reply = try await ask(.start(socket: socket), within: .seconds(10))

        guard reply.status == SessionExitStatus.done, let pid = reply.pid else {
            throw Self.failure(in: reply)
        }

        return pid
    }
}
