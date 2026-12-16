//
//  HolderEndWatch.swift
//  Zutto Agent
//

import Dispatch
import ZuttoRelay

/// Says once when a holder ends, whoever's child it is: the daemon's own, or one a
/// daemon before it started, which this one adopted. The daemon ignores the signal
/// for a child's end, so a child is not waited for either: the system's watch for a
/// process's end sees both alike (`Platform.watchEnd`), on the main queue: a dispatch
/// source for the process on macOS, a look at the process on Linux, which looks soon
/// when it is told that the holder may have ended (`hint`), as when the watch
/// connection to the holder ended.
///
/// The watch is made for a process id, which names whatever has the number now. A
/// holder that ended before it was watched is found by its start
/// (`ProgramProcesses.started`), which a process of the same number later would not
/// have.
@MainActor
final class HolderEndWatch {
    let holder: HolderProcess

    private var watch: (any ProcessEndWatching)?

    private var ended: (@MainActor (HolderProcess) -> Void)?

    init(_ holder: HolderProcess, ended: @escaping @MainActor (HolderProcess) -> Void) {
        self.holder = holder
        self.ended = ended

        watch = Platform.watchEnd(of: holder.pid, started: holder.started, on: .main) { [weak self] in
            MainActor.assumeIsolated {
                self?.end()
            }
        }

        if ProgramProcesses.started(holder.pid) != holder.started {
            Task { [weak self] in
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
