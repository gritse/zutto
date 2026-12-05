//
//  DescriptorTransport+Writing.swift
//  Hangar
//

import Foundation
import Synchronization

// Writing what this end sends, once it is in the queue
// (`DescriptorTransport+Sending.swift`).
//
// One task writes, with `write(2)`, which on a descriptor that does not block writes
// what fits and returns. When the pipe is full, the task asks the watch on the
// descriptor to wake it once there is room, and takes that back when nothing waits
// any more. Only the task
// sets that handler, and only the task closes the descriptor, so neither is ever done
// from two places at once.
//
// Writing ends in one of three ways. This end closed the connection: what waits is
// written first. Writing failed, as it does once the peer is gone: what waits is
// dropped, and reading goes on to its own end, so that what the peer said before it
// went is still read. Or the connection is lost from this end, by a send that did not
// fit or by `cut`: both directions are over.

extension DescriptorTransport {
    /// What the writer task found when it wrote.
    private enum WriteOutcome {
        /// Nothing waits.
        case empty

        /// The pipe is full, and something still waits.
        case full

        /// Writing is over.
        case over
    }

    /// Writes what waits each time it is woken, until writing is over. Then it closes
    /// the descriptor, which the peer reads as the end, and lets go of whoever waits
    /// for the queue to be empty.
    ///
    /// `@concurrent`: it runs on no actor, whoever made the transport.
    @concurrent
    func write(whenWoken wakes: AsyncStream<Void>) async {
        var isWaitingForRoom = false

        loop: for await _ in wakes {
            switch writeWhatWaits() {
            case .empty:
                if isWaitingForRoom {
                    isWaitingForRoom = false
                    writer.whenWritable(nil)
                }

            case .full:
                if !isWaitingForRoom {
                    isWaitingForRoom = true

                    writer.whenWritable { [wake] in
                        wake.yield()
                    }
                }

            case .over:
                break loop
            }
        }

        writer.whenWritable(nil)
        writer.close()

        // Whatever was sent in the meantime is dropped with the rest.
        finishWriting()
    }

    /// Writes from the head of the queue until nothing waits or the pipe is full.
    private func writeWhatWaits() -> WriteOutcome {
        while true {
            guard let head = nextToWrite() else {
                return isOverWhenEmpty() ? .over : .empty
            }

            // Written outside the lock, so that a send is never held up by it. The
            // head stays what it is meanwhile: only this task takes from the queue.
            let written = head.withUnsafeBytes { buffer in
                Platform.write(writeDescriptor, buffer.baseAddress, buffer.count)
            }

            let code = errno

            if written >= 0 {
                outbox.withLock { $0.queue.consume(written) }

                continue
            }

            switch code {
            case EAGAIN:
                return .full

            case EINTR:
                continue

            default:
                logWriteFailure(code)
                outbox.withLock { $0.isOver = true }

                return .over
            }
        }
    }

    /// Says in the log why writing ended. A peer that is gone is the usual reason, and
    /// not this end's failure: a window that closes its tab stops reading at once,
    /// while its session may still be writing. So that is a notice, and anything else
    /// an error. Linux tells a peer that went with something unread as a connection
    /// that was reset.
    private func logWriteFailure(_ code: Int32) {
        guard code != EPIPE, code != ECONNRESET else {
            log.notice("Nothing reads the connection any more, and what was still to be sent is dropped")

            return
        }

        log.error("The connection could not be written to: \(String(cString: strerror(code)))")
    }

    /// What is written next, or `nil` when nothing is: nothing waits, or writing is
    /// over. Whoever waits for the queue to be empty goes on when it is found so, in
    /// the same look at it, so that nothing sent in between is missed.
    private func nextToWrite() -> ArraySlice<UInt8>? {
        let (head, waiting) = outbox.withLock { outbox -> (ArraySlice<UInt8>?, [CheckedContinuation<Void, Never>]) in
            guard !outbox.isOver else {
                return (nil, [])
            }

            if let head = outbox.queue.head {
                return (head, [])
            }

            let waiting = outbox.waiting

            outbox.waiting = []

            return (nil, waiting)
        }

        for continuation in waiting {
            continuation.resume()
        }

        return head
    }

    /// Whether writing is over now that nothing is written: the connection is lost,
    /// or this end closed it and everything that waited is out.
    private func isOverWhenEmpty() -> Bool {
        outbox.withLock { outbox in
            outbox.isOver || (outbox.isClosing && outbox.queue.isEmpty)
        }
    }

    /// Writing is over: nothing waits any more, and nothing is taken.
    private func finishWriting() {
        let waiting = outbox.withLock { outbox in
            let waiting = outbox.waiting

            outbox.isOver = true
            outbox.queue = SendQueue(limit: outbox.queue.limit)
            outbox.waiting = []

            return waiting
        }

        for continuation in waiting {
            continuation.resume()
        }
    }
}
