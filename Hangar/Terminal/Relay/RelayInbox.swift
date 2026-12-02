//
//  RelayInbox.swift
//  Hangar
//

import Foundation

/// Where everything the relay has to know of is put, by whoever notices it, and from
/// where the relay takes it in the order it was put in.
///
/// A shell can print faster than its output is read twice and drawn. The inbox holds
/// what waits, so it would grow without end. Instead whoever puts in the shell's output
/// waits while too much of it is still unread, which in turn makes the program wait, as
/// a terminal that reads slowly always does. SwiftTerm reads a shell's output on a thread
/// of its own, where waiting is how it is meant to be held back (`TerminalIOPipeline.swift`
/// at `6d86d9f`: "Blocking here IS the backpressure mechanism").
///
/// The output is put in first, and the wait comes after. So whatever was handed over is
/// in the inbox before anything that is put in later, such as the end of the shell,
/// which another thread reports and which never waits.
///
/// `@unchecked Sendable`: the count of what waits and the flag are only read and
/// written with `condition` locked. `NSCondition` is used because a thread has to
/// sleep until the relay has caught up, which no lock of the Synchronization module
/// lets it do.
nonisolated final class RelayInbox: @unchecked Sendable {
    /// What was put in, in order. One reader takes it: the relay.
    let inputs: AsyncStream<RelayInput>

    private let continuation: AsyncStream<RelayInput>.Continuation

    /// How many bytes of the shell's output may wait before more has to wait outside.
    private let limit: Int

    private let condition = NSCondition()

    /// How many bytes of the shell's output were put in and not yet taken.
    private var waiting = 0

    private var isClosed = false

    /// - Parameter limit: How many bytes of the shell's output may wait unread. A megabyte
    ///   is a fraction of a second of a program that prints as fast as it can, so Control-C
    ///   still stops what is on screen at once.
    init(limit: Int = 1 << 20) {
        self.limit = limit

        (inputs, continuation) = AsyncStream.makeStream(of: RelayInput.self)
    }

    /// Puts in what the shell printed, and returns once less than the limit is waiting
    /// again. So call it from the thread that reads the shell, never from the main thread.
    func shellPrinted(_ bytes: [UInt8]) {
        condition.lock()
        waiting += bytes.count
        condition.unlock()

        continuation.yield(.shellPrinted(bytes))

        condition.lock()

        while waiting >= limit, !isClosed {
            condition.wait()
        }

        condition.unlock()
    }

    /// Puts in anything else. It never waits.
    func put(_ input: RelayInput) {
        continuation.yield(input)
    }

    /// The relay is done with an input: it was read, and the window has what came of it.
    func taken(_ input: RelayInput) {
        guard case .shellPrinted(let bytes) = input else {
            return
        }

        condition.lock()
        waiting -= bytes.count
        condition.broadcast()
        condition.unlock()
    }

    /// Ends the inbox. What is put in from now on is dropped, and nobody waits any more.
    func close() {
        continuation.finish()

        condition.lock()
        isClosed = true
        condition.broadcast()
        condition.unlock()
    }
}
