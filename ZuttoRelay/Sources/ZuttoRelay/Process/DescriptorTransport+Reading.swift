//
//  DescriptorTransport+Reading.swift
//  Zutto
//

import Foundation
import Synchronization

// Reading what the peer sent. The watch on the descriptor calls the handler on a
// thread of the system's when there is something to read, and the handler reads with
// `read(2)`, which on a descriptor that does not block returns at once. Not with
// `FileHandle.availableData`: that waits, and raises an Objective-C exception when
// reading fails.
//
// Reading ends once: the peer closed its end, reading failed, or this end closed the
// connection or lost it. The flag that says so is set under the lock the handler reads
// under. So the descriptor is never closed in the middle of a read, and never read
// once it is closed, when its number may be another file's.
//
// A peer that closed with something of ours unread is told by Linux as a connection
// that was reset. That is the peer's end like any other, and what the peer sent before
// it closed is read first.

extension DescriptorTransport {
    /// What a call of the handler found.
    private enum ReadOutcome {
        /// There may be more to read, now or later.
        case open

        /// The peer closed its end.
        case ended

        /// The peer closed its end, and had not read all that was sent to it.
        case reset

        /// Reading failed, with this `errno`.
        case failed(Int32)

        /// As many bytes were read as may be (`readLimit`).
        case readAll
    }

    /// Has the peer's bytes read as they arrive. Called once, when the transport is made.
    func startReading() {
        reader.whenReadable { [self] in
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
        reader.whenReadable(nil)
        reader.close()
        incoming.finish()
    }

    /// Reads what is there, a few reads at most, and hands it on.
    private func readWhatArrived() {
        let outcome = inbox.withLock { inbox -> ReadOutcome in
            guard !inbox.isOver else {
                return .open
            }

            return read(into: &inbox)
        }

        switch outcome {
        case .open:
            return

        case .ended:
            break

        case .reset:
            log.notice("The peer closed the connection before it had read all that was sent to it")

        case .failed(let code):
            log.error("The connection could not be read: \(String(cString: strerror(code)))")

        case .readAll:
            break
        }

        stopReading()
    }

    /// Reads until nothing is left to read for now, the handler's share is used up,
    /// or as much was read as may be.
    private func read(into inbox: inout Inbox) -> ReadOutcome {
        var reads = 0

        while reads < Self.readsPerCall {
            guard inbox.left > 0 else {
                return .readAll
            }

            let room = min(inbox.scratch.count, inbox.left)
            let count = inbox.scratch.withUnsafeMutableBytes { buffer in
                Platform.read(readDescriptor, buffer.baseAddress, room)
            }

            let code = errno

            if count > 0 {
                incoming.yield(Array(inbox.scratch[..<count]))
                inbox.left -= count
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

            case ECONNRESET:
                return .reset

            default:
                return .failed(code)
            }
        }

        return .open
    }
}
