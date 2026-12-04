//
//  DescriptorPipes.swift
//  HangarTests
//

import Darwin
@testable import Hangar

/// Real pipes, and pairs of connected sockets, for tests of what reads and writes file
/// descriptors, and what a test does to a descriptor by hand when it plays the other
/// end.
///
/// Nothing here holds a thread: a read that has to wait looks again a moment later.
nonisolated enum DescriptorPipes {
    /// One pipe, made with `pipe(2)`: what is written to `writing` is read from `reading`.
    ///
    /// Neither end goes to a program that is started meanwhile: the tests start
    /// `hangar-session`, and a process that held a test's pipe would keep its end
    /// from being read.
    static func pipe() -> (reading: Int32, writing: Int32) {
        var descriptors: [Int32] = [-1, -1]

        _ = Darwin.pipe(&descriptors)

        for descriptor in descriptors {
            DescriptorFlags.setCloseOnExec(descriptor)
        }

        return (descriptors[0], descriptors[1])
    }

    /// Two transports back to back, over two pipes: what one sends, the other receives.
    static func transports(
        sendLimit: Int = DescriptorTransport.usualSendLimit,
        log: SessionLog = .none
    ) -> (DescriptorTransport, DescriptorTransport) {
        let toSecond = pipe()
        let toFirst = pipe()

        return (
            DescriptorTransport(reading: toFirst.reading, writing: toSecond.writing, sendLimit: sendLimit, log: log),
            DescriptorTransport(reading: toSecond.reading, writing: toFirst.writing, sendLimit: sendLimit, log: log)
        )
    }

    /// Two sockets that are connected to each other, made with `socketpair(2)`: what
    /// is written to one is read from the other. Neither goes to a program that is
    /// started meanwhile, and writing to one whose peer is closed raises no SIGPIPE.
    static func socketPair() -> (Int32, Int32) {
        var descriptors: [Int32] = [-1, -1]

        _ = socketpair(AF_UNIX, SOCK_STREAM, 0, &descriptors)

        for descriptor in descriptors {
            DescriptorFlags.setCloseOnExec(descriptor)
            DescriptorFlags.setNoSigPipe(descriptor)
        }

        return (descriptors[0], descriptors[1])
    }

    /// Two transports back to back, each over one of two connected sockets.
    static func socketTransports(
        sendLimit: Int = DescriptorTransport.usualSendLimit,
        log: SessionLog = .none
    ) -> (DescriptorTransport, DescriptorTransport) {
        let (first, second) = socketPair()

        return (
            DescriptorTransport(socket: first, sendLimit: sendLimit, log: log)!,
            DescriptorTransport(socket: second, sendLimit: sendLimit, log: log)!
        )
    }

    /// Writes bytes with one `write(2)`.
    ///
    /// - Returns: What `write` returned: how many bytes it took, or -1.
    @discardableResult
    static func write(_ bytes: [UInt8], to descriptor: Int32) -> Int {
        bytes.withUnsafeBytes { buffer in
            Darwin.write(descriptor, buffer.baseAddress, buffer.count)
        }
    }

    /// Reads until this many bytes arrived, the other end closed, or time ran out.
    ///
    /// - Returns: What arrived by then.
    static func read(_ count: Int, from descriptor: Int32, timeout: Duration = .seconds(20)) async -> [UInt8] {
        await read(from: descriptor, upTo: count, timeout: timeout).bytes
    }

    /// Reads until the other end closed, or time ran out.
    ///
    /// - Returns: What arrived, and whether the end was reached.
    static func readToEnd(of descriptor: Int32, timeout: Duration = .seconds(20)) async -> (bytes: [UInt8], ended: Bool) {
        await read(from: descriptor, upTo: .max, timeout: timeout)
    }

    private static func read(from descriptor: Int32, upTo count: Int, timeout: Duration) async -> (bytes: [UInt8], ended: Bool) {
        let deadline = ContinuousClock.now + timeout
        var bytes: [UInt8] = []
        var scratch = [UInt8](repeating: 0, count: 64 << 10)

        DescriptorFlags.setNonBlocking(descriptor)

        while bytes.count < count, ContinuousClock.now < deadline {
            let wanted = min(scratch.count, count - bytes.count)

            let got = scratch.withUnsafeMutableBytes { buffer in
                Darwin.read(descriptor, buffer.baseAddress, wanted)
            }

            if got > 0 {
                bytes += scratch[..<got]
            } else if got == 0 {
                return (bytes, true)
            } else {
                try? await Task.sleep(for: .milliseconds(1))
            }
        }

        return (bytes, false)
    }

    /// What `ioctl` is asked for the number of bytes that wait to be read: `FIONREAD`.
    /// The SDK makes it with a macro that Swift does not read, `_IOR('f', 127, int)`,
    /// so its value is written out, as SwiftTerm does (`Pty.swift` 175 at `6d86d9f`).
    private static let bytesWaitingRequest: UInt = 0x4004_667F

    /// How many bytes wait in a pipe to be read from this descriptor, without
    /// reading any. Nothing when the system does not say.
    static func bytesWaiting(on descriptor: Int32) -> Int {
        var count: Int32 = 0

        guard ioctl(descriptor, bytesWaitingRequest, &count) == 0 else {
            return 0
        }

        return Int(count)
    }

    /// Whether a program started from this process is kept from getting the descriptor.
    static func isClosedOnExec(_ descriptor: Int32) -> Bool {
        let flags = fcntl(descriptor, F_GETFD)

        return flags >= 0 && flags & FD_CLOEXEC != 0
    }

    /// How many descriptors this process has open.
    static var openCount: Int {
        (0..<getdtablesize()).count { fcntl($0, F_GETFD) >= 0 }
    }
}
