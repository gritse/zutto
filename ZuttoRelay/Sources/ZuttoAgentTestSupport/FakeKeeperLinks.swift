//
//  FakeKeeperLinks.swift
//  ZuttoTests
//

import Synchronization
@testable import ZuttoAgent
@testable import ZuttoRelay

/// What a keeper points at its program and takes away, recorded in place of the
/// stable link and the login job (`KeeperLinks`): the programs it was pointed at, in
/// order, and how many times the login jobs were taken away.
nonisolated final class FakeKeeperLinks: KeeperLinks {
    private struct Calls {
        var pointed: [String] = []
        var loginJobsRemoved = 0
    }

    private let calls = Mutex(Calls())

    init() {}

    var pointed: [String] {
        calls.withLock { $0.pointed }
    }

    var loginJobsRemoved: Int {
        calls.withLock { $0.loginJobsRemoved }
    }

    func point(at program: String, log: SessionLog) {
        calls.withLock { $0.pointed.append(program) }
    }

    func removeLoginJobs(log: SessionLog) {
        calls.withLock { $0.loginJobsRemoved += 1 }
    }
}
