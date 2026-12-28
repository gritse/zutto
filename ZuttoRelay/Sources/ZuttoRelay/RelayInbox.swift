//
//  RelayInbox.swift
//  Zutto
//

import Foundation

/// Where everything the relay has to know of is put, by whoever notices it, and from
/// where the relay takes it in the order it was put in.
///
/// A shell can print faster than its output is read twice and drawn. The inbox holds
/// what waits, so it would grow without end. Instead whoever puts in the shell's output
/// waits while too much of it was not shown by the window yet, which in turn makes the
/// program wait, as a terminal that reads slowly always does. The window gives back what
/// it has shown. SwiftTerm reads a shell's output on a thread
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

    /// How many bytes of the shell's output were put in and not yet shown by the window.
    private var waiting = 0

    /// At how many unshown bytes `windowHasRoom` is put in, once, while that is asked.
    private var toldAt: Int?

    private var isClosed = false

    /// - Parameter limit: How many bytes of the shell's output may wait unshown. A megabyte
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

    /// The window has shown this many bytes of what the shell printed, so they wait no
    /// longer.
    func giveBack(_ bytes: Int) {
        condition.lock()
        waiting -= bytes

        let hasRoom = takeWhetherThereIsRoom()

        condition.broadcast()
        condition.unlock()

        if hasRoom {
            continuation.yield(.windowHasRoom)
        }
    }

    /// The window was sent this many bytes beside the shell's output, pictures from
    /// earlier. It gives them back as it does the others, and they count with them.
    func alsoSent(_ bytes: Int) {
        condition.lock()
        waiting += bytes
        condition.unlock()
    }

    /// Puts `windowHasRoom` in once no more than this many bytes are unshown, which may
    /// be now. It comes once for each time this is called.
    func tellWhenShown(downTo bytes: Int) {
        condition.lock()
        toldAt = bytes

        let hasRoom = takeWhetherThereIsRoom()

        condition.unlock()

        if hasRoom {
            continuation.yield(.windowHasRoom)
        }
    }

    /// Whether no more than this many bytes are unshown now.
    func isShown(downTo bytes: Int) -> Bool {
        condition.lock()

        defer {
            condition.unlock()
        }

        return waiting <= bytes
    }

    /// With `condition` locked: whether it is time to say that there is room, and then
    /// not again until that is asked again.
    private func takeWhetherThereIsRoom() -> Bool {
        guard let bytes = toldAt, waiting <= bytes else {
            return false
        }

        toldAt = nil

        return true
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
