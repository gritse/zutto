//
//  FakeWallClock.swift
//  ZuttoTests
//

import Synchronization

/// A wall clock a test sets by hand, for what takes the moment a state of a program
/// began (a session, a holder's watch): it says the moment it was set to last, in
/// milliseconds since 1970, or that the moment is not known.
nonisolated final class FakeWallClock: Sendable {
    private let moment: Mutex<Int?>

    init(_ moment: Int? = nil) {
        self.moment = Mutex(moment)
    }

    /// What is handed in as the clock.
    var read: @Sendable () -> Int? {
        { self.moment.withLock { $0 } }
    }

    func set(_ moment: Int?) {
        self.moment.withLock { $0 = moment }
    }
}
