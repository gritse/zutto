//
//  TestServerNotes.swift
//  Zutto
//

import NIOCore
import NIOSSH
import Synchronization

/// What the test's server keeps of its connections, for the test to read and to end.
final class TestServerNotes: Sendable {
    private struct Kept {
        var connections: [any Channel] = []
        var users: [String] = []
        var channels = 0
        var sent = 0
        var unanswered: [EventLoopPromise<NIOSSHUserAuthenticationOutcome>] = []
    }

    private let kept = Mutex(Kept())

    var users: [String] {
        kept.withLock { $0.users }
    }

    var open: Int {
        kept.withLock { $0.connections.count(where: \.isActive) }
    }

    var programs: Int {
        kept.withLock { $0.channels }
    }

    var sent: Int {
        kept.withLock { $0.sent }
    }

    /// So many bytes more of a program's output left the server.
    func left(_ bytes: Int) {
        kept.withLock { $0.sent += bytes }
    }

    func connected(_ channel: any Channel) {
        kept.withLock { $0.connections.append(channel) }
    }

    func asked(by user: String) {
        kept.withLock { $0.users.append(user) }
    }

    /// A login that is never answered: its promise is kept, as one that is dropped
    /// unanswered stops the test.
    func keep(_ promise: EventLoopPromise<NIOSSHUserAuthenticationOutcome>) {
        kept.withLock { $0.unanswered.append(promise) }
    }

    func giveUpLogins() {
        let unanswered = kept.withLock { kept in
            defer { kept.unanswered = [] }

            return kept.unanswered
        }

        for promise in unanswered {
            promise.succeed(.failure)
        }
    }

    /// - Returns: Whether one more channel is taken.
    func takeChannel(of most: Int) -> Bool {
        kept.withLock { kept in
            guard kept.channels < most else {
                return false
            }

            kept.channels += 1

            return true
        }
    }

    func channelClosed() {
        kept.withLock { $0.channels -= 1 }
    }

    func cut() {
        let connections = kept.withLock { $0.connections }

        for connection in connections {
            connection.close(promise: nil)
        }
    }
}
