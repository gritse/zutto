//
//  DescriptorTransport+Writing.swift
//  Hangar
//

import Darwin
import Foundation
import Synchronization

// Writing what this end sends. `send` only puts the bytes in the queue and wakes the
// writer task, so it never waits and makes no system call: it is called on the main
// actor.
//
// One task writes, with `write(2)`, which on a descriptor that does not block writes
// what fits and returns. When the pipe is full, the task asks `FileHandle` to wake it
// once there is room, and takes that back when nothing waits any more. Only the task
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

    /// What became of something that was sent.
    private enum Sent {
        case queued
        case dropped

        /// It did not fit, with this many bytes waiting already.
        case refused(waiting: Int)
    }

    func send(_ bytes: [UInt8]) {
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
            log("The connection is given up: its peer does not read, and \(waiting) bytes wait to be sent")
            cut()
        }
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
                    writer.writeabilityHandler = nil
                }

            case .full:
                if !isWaitingForRoom {
                    isWaitingForRoom = true

                    writer.writeabilityHandler = { [wake] _ in
                        wake.yield()
                    }
                }

            case .over:
                break loop
            }
        }

        writer.writeabilityHandler = nil

        try? writer.close()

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
                Darwin.write(writeDescriptor, buffer.baseAddress, buffer.count)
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
                log("The connection could not be written to: \(String(cString: strerror(code)))")
                outbox.withLock { $0.isOver = true }

                return .over
            }
        }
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
