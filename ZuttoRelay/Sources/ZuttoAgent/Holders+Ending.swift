//
//  Holders+Ending.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// How a holder is watched for its end and ended: SIGTERM, which ends its shell too,
// and SIGKILL when the same process is still there after as long as a shell has.
// Its socket's file is left to the look, which removes one that nothing serves.

extension Holders {
    /// Tells a holder to end, and kills it when it is still there after the end
    /// time. A socket whose holder is known already keeps its watch: one being
    /// ended is not told again, and another process on it is ended unwatched.
    func terminate(_ holder: HolderProcess) {
        let record = records[holder.socket]

        switch record?.phase {
        case .running(let watch) where watch.holder == holder:
            records[holder.socket]?.phase = .ending(watch)

        case .ending(let watch) where watch.holder == holder:
            return

        case nil:
            records[holder.socket, default: HolderRecord()].phase = .ending(watch(holder))

        default:
            break
        }

        kill(holder.pid, SIGTERM)

        Task { [endTime, log] in
            try? await Task.sleep(for: endTime)

            guard holder.runs else {
                return
            }

            log.error("The holder of \(holder.socket), process \(holder.pid), did not end in time, and is killed")
            kill(holder.pid, SIGKILL)
        }
    }

    /// A watch for a holder's end.
    func watch(_ holder: HolderProcess) -> HolderEndWatch {
        HolderEndWatch(holder, watching: watchEnd) { [weak self] ended in
            self?.holderEnded(ended)
        }
    }

    /// The holders told to end that have not ended yet.
    var endingHolders: [HolderProcess] {
        records.values.compactMap { record in
            guard case .ending(let watch) = record.phase else {
                return nil
            }

            return watch.holder
        }
    }

    /// Waits until every holder told to end has ended.
    func endingEnded() async {
        guard !endingHolders.isEmpty else {
            return
        }

        await withCheckedContinuation { endingWaiters.append($0) }
    }

    func endAll(_ sockets: [String], within limit: Duration) async -> Bool {
        for socket in sockets {
            end(socket: socket)
        }

        // A holder that runs on one of them and that no look has found yet.
        let wanted = Set(sockets)
        let listed = scan(folder)

        for holder in listed ?? [] where wanted.contains(holder.socket) && records[holder.socket]?.phase == nil {
            terminate(holder)
        }

        let ended = await TimeLimit.result(within: limit) { [weak self] in
            await self?.startsAndEndsOver()

            return true
        }

        if ended == nil {
            log.error("Holders told to end are still there, and are killed: \(self.endingHolders.map(\.pid))")
            killEnding()
        }

        return listed != nil
    }

    /// Waits until no holder is being started or ended: a start that lands while
    /// its socket is to end is ended then.
    private func startsAndEndsOver() async {
        while records.values.contains(where: { $0.isStartingOrEnding }) {
            await startsEnded()
            await endingEnded()
            await Task.yield()
        }
    }

    /// Kills the holders told to end that are still there, without waiting.
    func killEnding() {
        for holder in endingHolders where holder.runs {
            kill(holder.pid, SIGKILL)
        }
    }

    private func holderEnded(_ holder: HolderProcess) {
        if records[holder.socket]?.watch?.holder == holder {
            records[holder.socket]?.phase = nil
        }

        if endingHolders.isEmpty {
            for waiter in endingWaiters {
                waiter.resume()
            }

            endingWaiters = []
        }

        records[holder.socket, default: HolderRecord()].ended = holder
        log.notice("The holder of \(holder.socket), process \(holder.pid), ended")

        // What its watch still has to say decides its session: the look comes at
        // the watch's end, or a while later at the latest.
        guard !hearsTheLastWord(of: holder) else {
            return
        }

        whenChanged?()
    }
}
