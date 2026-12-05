//
//  Flag.swift
//  HangarTests
//

import Synchronization

/// A flag that one thread raises and another looks at: whether something that was to
/// happen elsewhere has happened.
nonisolated final class Flag: Sendable {
    private let raised = Mutex(false)

    var isRaised: Bool {
        raised.withLock { $0 }
    }

    func raise() {
        raised.withLock { $0 = true }
    }
}
