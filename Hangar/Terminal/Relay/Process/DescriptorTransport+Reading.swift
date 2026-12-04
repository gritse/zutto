//
//  DescriptorTransport+Reading.swift
//  Hangar
//

import Darwin
import Foundation
import Synchronization

// Reading what the peer sent. `FileHandle` calls the handler on a queue of its own
// when there is something to read, and the handler reads with `read(2)`, which on a
// descriptor that does not block returns at once. Not with `availableData`: that
// waits, and raises an Objective-C exception when reading fails.
//
// Reading ends once: the peer closed its end, reading failed, or this end closed the
// connection or lost it. The flag that says so is set under the lock the handler reads
// under. So the descriptor is never closed in the middle of a read, and never read
// once it is closed, when its number may be another file's.

extension DescriptorTransport {
    /// What a call of the handler found.
    private enum ReadOutcome {
        /// There may be more to read, now or later.
        case open

        /// The peer closed its end.
        case ended

        /// Reading failed, with this `errno`.
        case failed(Int32)
    }

    /// Has the peer's bytes read as they arrive. Called once, when the transport is made.
    func startReading() {
        reader.readabilityHandler = { [self] _ in
            readWhatArrived()
        }
    }

    /// Reading is over, from whichever side: the descriptor is closed and `received`
    /// ends. Only the first call does anything.
    func stopReading() {
        let wasOver = inbox.withLock { inbox in
            let wasOver = inbox.isOver

            inbox.isOver = true
            inbox.scratch = []

            return wasOver
        }

        guard !wasOver else {
            return
        }

        // At its end a descriptor counts as readable for good: without this the
        // handler would be called over and over.
        reader.readabilityHandler = nil

        try? reader.close()
        incoming.finish()
    }

    /// Reads what is there, a few reads at most, and hands it on.
    private func readWhatArrived() {
        let outcome = inbox.withLock { inbox -> ReadOutcome in
            guard !inbox.isOver else {
                return .open
            }

            return read(into: &inbox.scratch)
        }

        switch outcome {
        case .open:
            return

        case .ended:
            break

        case .failed(let code):
            log.error("The connection could not be read: \(String(cString: strerror(code)))")
        }

        stopReading()
    }

    /// Reads until nothing is left to read for now, or the handler's share is used up.
    private func read(into scratch: inout [UInt8]) -> ReadOutcome {
        var reads = 0

        while reads < Self.readsPerCall {
            let count = scratch.withUnsafeMutableBytes { buffer in
                Darwin.read(readDescriptor, buffer.baseAddress, buffer.count)
            }

            let code = errno

            if count > 0 {
                incoming.yield(Array(scratch[..<count]))
                reads += 1

                continue
            }

            if count == 0 {
                return .ended
            }

            switch code {
            case EAGAIN:
                return .open

            case EINTR:
                continue

            default:
                return .failed(code)
            }
        }

        return .open
    }
}
