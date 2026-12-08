//
//  Holders+Ending.swift
//  Hangar Agent
//

import Darwin
import HangarRelay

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
        HolderEndWatch(holder) { [weak self] ended in
            self?.holderEnded(ended)
        }
    }

    private func holderEnded(_ holder: HolderProcess) {
        if records[holder.socket]?.watch?.holder == holder {
            records[holder.socket]?.phase = nil
        }

        records[holder.socket, default: HolderRecord()].ended = holder
        log.notice("The holder of \(holder.socket), process \(holder.pid), ended")
        whenChanged?()
    }
}
