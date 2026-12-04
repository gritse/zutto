//
//  Collected.swift
//  HangarTests
//

import Synchronization

/// Keeps values that are handed over on any thread, in the order they came, for a
/// test to look at: what a server tells of its session, for one.
nonisolated final class Collected<Value: Sendable>: Sendable {
    private let kept = Mutex<[Value]>([])

    /// Everything so far, in order.
    var all: [Value] {
        kept.withLock { $0 }
    }

    func add(_ value: Value) {
        kept.withLock { $0.append(value) }
    }
}
