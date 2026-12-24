//
//  FakeSSHLink.swift
//  ZuttoEngine
//

internal import Synchronization
internal import ZuttoSSH

/// A connection a fake machine handed out. It runs nothing, and says whether it was
/// ended.
nonisolated final class FakeSSHLink: SSHLink {
    let events = AsyncStream<SSHLinkEvent> { $0.finish() }

    private let closed = Mutex(false)

    var isClosed: Bool {
        closed.withLock { $0 }
    }

    func run(_ command: String, within limit: Duration) async throws(SSHTrouble) -> any SSHProgram {
        throw .ended(.closedHere)
    }

    func proves(within limit: Duration) async -> Bool {
        false
    }

    func close() {
        closed.withLock { $0 = true }
    }
}
