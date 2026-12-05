//
//  DescriptorTransport+Sending.swift
//  Hangar
//

import Synchronization

// What whoever holds the transport does to what it sends: hand over bytes, wait for
// them to have left, and give them up. None of it touches the descriptor. `send` only
// puts the bytes in the queue and wakes the writer task
// (`DescriptorTransport+Writing.swift`), so it never waits and makes no system call:
// it is called on the main actor.

extension DescriptorTransport {
    /// What became of something that was sent.
    private enum Sent {
        case queued
        case dropped

        /// It was not taken, with this many bytes waiting already.
        case refused(waiting: Int)
    }

    public func send(_ bytes: [UInt8]) {
        guard !bytes.isEmpty else {
            return
        }

        let sent = outbox.withLock { outbox -> Sent in
            guard !outbox.isClosing, !outbox.isOver else {
                return .dropped
            }

            guard outbox.queue.append(bytes) else {
                return .refused(waiting: outbox.queue.count)
            }

            return .queued
        }

        switch sent {
        case .queued:
            wake.yield()

        case .dropped:
            break

        case .refused(let waiting):
            // A peer that is there and does not read sends no end either, so reading
            // is ended from here.
            log.error("The connection is given up: its peer does not read, and \(waiting) bytes wait to be sent")
            cut()
        }
    }

    /// Returns once nothing waits to be written any more, or the connection is lost.
    /// A process that is about to exit waits for it, so that its last words leave.
    public func drained() async {
        await withCheckedContinuation { continuation in
            let isDrained = outbox.withLock { outbox in
                guard !outbox.queue.isEmpty, !outbox.isOver else {
                    return true
                }

                outbox.waiting.append(continuation)

                return false
            }

            if isDrained {
                continuation.resume()
            }
        }
    }

    /// Gives up what waits to be written: the connection is lost from this end, in
    /// both directions. Nothing more is read, what waits is dropped, and the writer
    /// task closes the descriptor.
    func cut() {
        stopReading()

        outbox.withLock { $0.isOver = true }
        wake.yield()
    }
}
