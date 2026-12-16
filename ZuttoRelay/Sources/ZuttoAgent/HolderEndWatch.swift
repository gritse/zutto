//
//  HolderEndWatch.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// Says once when a holder ends, whoever's child it is: the daemon's own, or one a
/// daemon before it started, which this one adopted. The daemon ignores the signal
/// for a child's end, so a child is not waited for either: the system's watch for a
/// process's end sees both alike (`Platform.watchEnd`), on the main queue: a dispatch
/// source for the process on macOS, a look at the process on Linux, which looks soon
/// when it is told that the holder may have ended (`hint`), as when the watch
/// connection to the holder ended.
///
/// The watch is made for a process id, which names whatever has the number now, and
/// the holder's start: a holder that ended before it was watched, or whose number
/// another process has now, is said to have ended by the watch itself, as one that
/// ended and is not waited for yet. A test hands in a watch of its own
/// (`Making`).
@MainActor
final class HolderEndWatch {
    /// What makes the watch for a process's end: the system's, on the main queue,
    /// or a test's.
    typealias Making = @MainActor (_ pid: pid_t, _ started: UInt64, _ ended: @escaping @Sendable () -> Void) -> any ProcessEndWatching

    /// The system's watch, on the main queue.
    nonisolated static let system: Making = { pid, started, ended in
        Platform.watchEnd(of: pid, started: started, on: .main, then: ended)
    }

    let holder: HolderProcess

    private var watch: (any ProcessEndWatching)?

    private var ended: (@MainActor (HolderProcess) -> Void)?

    init(_ holder: HolderProcess, watching making: Making = HolderEndWatch.system, ended: @escaping @MainActor (HolderProcess) -> Void) {
        self.holder = holder
        self.ended = ended

        watch = making(holder.pid, holder.started) { [weak self] in
            MainActor.assumeIsolated {
                self?.end()
            }
        }
    }

    /// Something suggests that the holder ended: the watch looks soon, where it
    /// looks.
    func hint() {
        watch?.hint()
    }

    /// Watches no more, and says nothing.
    func cancel() {
        ended = nil
        watch?.cancel()
    }

    private func end() {
        guard let ended else {
            return
        }

        cancel()
        ended(holder)
    }
}
