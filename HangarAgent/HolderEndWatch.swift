//
//  HolderEndWatch.swift
//  Hangar Agent
//

import Dispatch
import HangarRelay

/// Says once when a holder ends, whoever's child it is: the daemon's own, or one a
/// daemon before it started, which this one adopted. The daemon ignores the signal
/// for a child's end, so a child is not waited for either: a dispatch source for the
/// process's exit sees both alike.
///
/// The source is made for a process id, which names whatever has the number now. A
/// holder that ended before the source watched it is found by its start
/// (`ProgramProcesses.started`), which a process of the same number later would not
/// have.
@MainActor
final class HolderEndWatch {
    let holder: HolderProcess

    private let source: any DispatchSourceProcess
    private var ended: (@MainActor (HolderProcess) -> Void)?

    init(_ holder: HolderProcess, ended: @escaping @MainActor (HolderProcess) -> Void) {
        self.holder = holder
        self.ended = ended
        source = DispatchSource.makeProcessSource(identifier: holder.pid, eventMask: .exit, queue: .main)

        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.end()
            }
        }

        source.resume()

        if ProgramProcesses.started(holder.pid) != holder.started {
            Task { [weak self] in
                self?.end()
            }
        }
    }

    /// Watches no more, and says nothing.
    func cancel() {
        ended = nil
        source.cancel()
    }

    private func end() {
        guard let ended else {
            return
        }

        cancel()
        ended(holder)
    }
}
