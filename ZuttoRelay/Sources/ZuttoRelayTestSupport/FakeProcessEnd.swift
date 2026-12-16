//
//  FakeProcessEnd.swift
//  ZuttoTests
//

import Dispatch
import Foundation
import Synchronization
@testable import ZuttoRelay

/// Processes a test plays, by number and start, and the watches for their ends made
/// on them (`watch(of:started:then:)`, in place of `Platform.watchEnd`): each a look
/// at the processes (`ProcessEndLook`) on the main queue, at once, then by itself
/// only once an hour, and every few milliseconds for a while after a hint. So a
/// process that ended is seen at once after a hint, and not without one in a test's
/// time.
///
/// A process ends as the test says: it is gone, another starts with its number, or
/// it ended and is not waited for yet (a zombie).
nonisolated final class FakeProcessEnd: Sendable {
    private struct Played {
        var started: UInt64
        var isZombie = false
    }

    /// How often a watch looks: once an hour by itself, every 5 ms for 10 s after
    /// a hint.
    static let pace = ProcessEndLook.Pace(usual: .seconds(3600), hinted: .milliseconds(5), hintLasts: .seconds(10))

    private let processes = Mutex<[pid_t: Played]>([:])
    private let looked = Mutex(0)

    init() {}

    /// A process starts with a number, at a moment.
    func start(_ pid: pid_t, at started: UInt64) {
        processes.withLock { $0[pid] = Played(started: started) }
    }

    /// The process with this number is gone.
    func end(_ pid: pid_t) {
        processes.withLock { $0[pid] = nil }
    }

    /// The process with this number ended, and is not waited for yet.
    func becomeZombie(_ pid: pid_t) {
        processes.withLock { $0[pid]?.isZombie = true }
    }

    /// How many times the watches looked.
    var looks: Int {
        looked.withLock { $0 }
    }

    /// Watches a process played here for its end, as `Platform.watchEnd` watches
    /// one of the system's: on the main queue, ended when the process with its
    /// number is gone, started at another moment, or a zombie.
    func watch(of pid: pid_t, started: UInt64, then ended: @escaping @Sendable () -> Void) -> any ProcessEndWatching {
        ProcessEndLook(pace: Self.pace, on: .main, isGone: { [self] in
            looked.withLock { $0 += 1 }

            return processes.withLock { processes in
                guard let played = processes[pid] else {
                    return true
                }

                return played.started != started || played.isZombie
            }
        }, then: ended)
    }
}
