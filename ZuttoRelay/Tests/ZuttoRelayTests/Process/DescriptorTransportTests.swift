//
//  DescriptorTransportTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The transport over two file descriptors, on real pipes, and over one socket. Either
/// two transports are put back to back, or the test plays the other end by hand,
/// reading and writing the pipes' descriptors, or the other socket, itself.
///
/// The tests run one after the other, for the reason `SessionServerTests` gives.
@Suite(.serialized)
@MainActor
struct DescriptorTransportTests {
    /// A transport, and the other ends of its two pipes, which the test holds.
    private struct ByHand {
        let transport: DescriptorTransport

        /// Where the test writes what the transport is to receive.
        let toTransport: Int32

        /// Where the test reads what the transport sent.
        let fromTransport: Int32

        /// Closes the test's two ends.
        func closeBoth() {
            close(toTransport)
            close(fromTransport)
        }
    }

    private func byHand(sendLimit: Int = DescriptorTransport.usualSendLimit, readLimit: Int = .max, log: LogLines = LogLines()) -> ByHand {
        let incoming = DescriptorPipes.pipe()
        let outgoing = DescriptorPipes.pipe()

        // The test's own writes must not end the tests either.
        DescriptorFlags.setNoSigPipe(incoming.writing)

        return ByHand(
            transport: DescriptorTransport(
                reading: incoming.reading,
                writing: outgoing.writing,
                sendLimit: sendLimit,
                readLimit: readLimit,
                log: log.log
            ),
            toTransport: incoming.writing,
            fromTransport: outgoing.reading
        )
    }

    /// Everything a transport receives until its stream ends, as one run of bytes:
    /// where a pipe cuts what it carries is not for a test to say.
    private func everything(from transport: DescriptorTransport) async -> [UInt8] {
        var bytes: [UInt8] = []

        for await chunk in transport.received {
            bytes += chunk
        }

        return bytes
    }

    /// Bytes that tell where they are, so that a missing or misplaced part shows: 251
    /// different ones over and over, which no piece a pipe carries is a multiple of.
    /// They are made by doubling, because megabytes made one byte at a time would
    /// hold up the main actor, where other suites wait.
    private func pattern(_ count: Int) -> [UInt8] {
        var bytes = (0..<251).map { UInt8($0) }

        while bytes.count < count {
            bytes += bytes
        }

        return Array(bytes.prefix(count))
    }

    // MARK: Two transports back to back

    @Test func thousandSmallSendsArriveInOrder() async {
        let (first, second) = DescriptorPipes.transports()

        for number in 0..<1000 {
            first.send([UInt8(truncatingIfNeeded: number), UInt8(truncatingIfNeeded: number >> 8), 255])
        }

        first.close()

        let expected = (0..<1000).flatMap { number -> [UInt8] in
            [UInt8(truncatingIfNeeded: number), UInt8(truncatingIfNeeded: number >> 8), 255]
        }

        #expect(await everything(from: second) == expected)

        second.close()
    }

    @Test func eachEndReceivesOnlyWhatTheOtherSent() async {
        let (first, second) = DescriptorPipes.transports()

        first.send([1])
        second.send([2])
        first.send([3])
        first.close()

        #expect(await everything(from: second) == [1, 3])

        second.close()

        // The first end stopped receiving when it closed: it has what had arrived
        // by then, which may be nothing, and never what it sent itself.
        let arrived = await everything(from: first)

        #expect([[], [2]].contains(arrived))
    }

    /// A transport that may read so many bytes reads no more, however much waits,
    /// and its reading ends there, with nothing said in the log.
    @Test func transportReadsNoMoreThanItsReadLimit() async {
        let log = LogLines()
        let hand = byHand(readLimit: 1000, log: log)
        let sent = pattern(3000)

        // Less than any pipe holds: all of it waits to be read.
        #expect(DescriptorPipes.write(sent, to: hand.toTransport) == sent.count)

        var arrived: [UInt8] = []

        for await bytes in hand.transport.received {
            arrived += bytes
        }

        #expect(arrived == Array(sent.prefix(1000)))
        #expect(log.lines.isEmpty)

        hand.transport.close()
        hand.closeBoth()
    }

    /// The end that closes has said its last, and that still arrives: a megabyte is
    /// far more than a pipe holds, so most of it waits when `close` is called.
    @Test func whatWasSentBeforeClosingStillArrivesAndThenTheEnd() async {
        let hand = byHand()
        let sent = pattern(1 << 20)

        hand.transport.send(sent)
        hand.transport.close()

        let (arrived, ended) = await DescriptorPipes.readToEnd(of: hand.fromTransport)

        #expect(arrived == sent)
        #expect(ended)

        hand.closeBoth()
    }

    @Test func whatIsSentAfterClosingIsDropped() async {
        let hand = byHand()

        hand.transport.send([1, 2])
        hand.transport.close()
        hand.transport.send([3])

        let (arrived, ended) = await DescriptorPipes.readToEnd(of: hand.fromTransport)

        #expect(arrived == [1, 2])
        #expect(ended)

        hand.closeBoth()
    }

    @Test func closingTwiceIsClosingOnce() async {
        let (first, second) = DescriptorPipes.transports()

        first.send([1])
        first.close()
        first.close()

        #expect(await everything(from: second) == [1])

        second.close()
        second.close()
    }

    // MARK: The other end by hand

    @Test func bytesWrittenThreeAtATimeArriveAndJoinAgain() async {
        let hand = byHand()
        let sent = pattern(3000)

        let writing = Task {
            var rest = sent[...]

            while !rest.isEmpty {
                DescriptorPipes.write(Array(rest.prefix(3)), to: hand.toTransport)
                rest = rest.dropFirst(3)

                await Task.yield()
            }

            close(hand.toTransport)
        }

        #expect(await everything(from: hand.transport) == sent)

        await writing.value
        hand.transport.close()
        close(hand.fromTransport)
    }

    /// Four megabytes, the size of a large paint, to a peer that reads a little at a
    /// time: the pipe is full over and over, and every write takes only a part.
    @Test func fourMegabytesArriveWholeAtAPeerThatReadsSlowly() async {
        let hand = byHand()
        let sent = pattern(4 << 20)
        var arrived: [UInt8] = []

        hand.transport.send(sent)

        while arrived.count < sent.count {
            let part = await DescriptorPipes.read(8 << 10, from: hand.fromTransport, timeout: .seconds(5))

            guard !part.isEmpty else {
                break
            }

            arrived += part

            if arrived.count % (512 << 10) == 0 {
                try? await Task.sleep(for: .milliseconds(1))
            }
        }

        #expect(arrived.count == sent.count)
        #expect(arrived == sent)

        hand.transport.close()
        hand.closeBoth()
    }

    @Test func peerThatClosesItsEndEndsWhatIsReceived() async {
        let hand = byHand()

        DescriptorPipes.write([7, 8, 9], to: hand.toTransport)
        close(hand.toTransport)

        #expect(await everything(from: hand.transport) == [7, 8, 9])

        hand.transport.close()
        close(hand.fromTransport)
    }

    // MARK: Waiting for what was sent to leave

    @Test func nothingToWriteIsDrainedAtOnce() async {
        let hand = byHand()

        await hand.transport.drained()

        hand.transport.close()
        hand.closeBoth()
    }

    /// What does not fit in the pipe waits for the peer to read, and so does whoever
    /// waits for it to leave.
    @Test func drainedReturnsOnlyOnceThePeerHasReadWhatWaited() async {
        let hand = byHand()
        let sent = pattern(1 << 20)
        let isDrained = Flag()

        hand.transport.send(sent)

        let draining = Task {
            await hand.transport.drained()

            isDrained.raise()
        }

        try? await Task.sleep(for: .milliseconds(200))

        #expect(!isDrained.isRaised)

        let arrived = await DescriptorPipes.read(sent.count, from: hand.fromTransport)

        await draining.value

        #expect(arrived == sent)
        #expect(isDrained.isRaised)

        hand.transport.close()
        hand.closeBoth()
    }

    @Test func cuttingLetsGoOfWhoeverWaitsAndEndsBothDirections() async {
        let hand = byHand()
        let isDrained = Flag()

        hand.transport.send(pattern(1 << 20))

        let draining = Task {
            await hand.transport.drained()

            isDrained.raise()
        }

        try? await Task.sleep(for: .milliseconds(100))

        #expect(!isDrained.isRaised)

        hand.transport.cut()

        await draining.value

        // What it had received by then is all there is, and the peer reads the end
        // after the part that was written already.
        #expect(await everything(from: hand.transport).isEmpty)
        #expect(await DescriptorPipes.readToEnd(of: hand.fromTransport).ended)

        hand.closeBoth()
    }

    // MARK: A peer that does not read, and one that is gone

    /// One send of more than may wait, to a peer that reads: it is taken whole and
    /// arrives whole, and the connection goes on. A paste is such a send, and a paste
    /// of more than the limit once lost the session.
    @Test func oneSendLargerThanTheLimitArrivesWholeAtAPeerThatReads() async {
        let log = LogLines()
        let hand = byHand(sendLimit: 64 << 10, log: log)
        let paste = pattern(1 << 20)

        hand.transport.send(paste)

        #expect(await DescriptorPipes.read(paste.count, from: hand.fromTransport) == paste)

        // The connection is still there, in both directions.
        hand.transport.send([7])
        DescriptorPipes.write([8], to: hand.toTransport)

        #expect(await DescriptorPipes.read(1, from: hand.fromTransport) == [7])

        hand.transport.close()
        close(hand.toTransport)

        #expect(await DescriptorPipes.readToEnd(of: hand.fromTransport).ended)
        #expect(log.lines.isEmpty)

        close(hand.fromTransport)
    }

    /// A peer that is there and reads nothing: once as much waits as may, the
    /// connection is given up, in both directions, and the log says so.
    @Test func sendToAPeerThatDoesNotReadLosesTheConnectionOnceTheLimitWaits() async {
        let log = LogLines()
        let hand = byHand(sendLimit: 256 << 10, log: log)
        let piece = pattern(64 << 10)

        // A pipe holds 64 KiB at most, so the limit waits after five or six of these.
        for _ in 0..<8 {
            hand.transport.send(piece)
        }

        #expect(await everything(from: hand.transport).isEmpty)

        await hand.transport.drained()

        #expect(log.hasError("does not read"))

        // Nothing is taken any more, so nothing waits.
        hand.transport.send([1, 2, 3])

        await hand.transport.drained()

        // The peer finds what the pipe held when the connection was given up, the
        // start of what was sent, and then the end.
        let (arrived, ended) = await DescriptorPipes.readToEnd(of: hand.fromTransport)
        let sent = Array(repeating: piece, count: 8).flatMap(\.self)

        #expect(ended)
        #expect(arrived.count < sent.count)
        #expect(arrived == Array(sent.prefix(arrived.count)))

        hand.closeBoth()
    }

    /// Writing to a pipe nobody reads raises SIGPIPE, which ends a process that did
    /// not ask otherwise: these tests, here. The transport asks otherwise. Writing
    /// is over then, and reading goes on to its own end, so that what the peer said
    /// before it went is still read.
    @Test func peerThatIsGoneEndsWritingAndNotTheProcess() async {
        let log = LogLines()
        let hand = byHand(log: log)

        DescriptorPipes.write([4, 5, 6], to: hand.toTransport)
        close(hand.fromTransport)

        hand.transport.send(pattern(100))

        await hand.transport.drained()
        await waitUntil { log.contains("Nothing reads the connection any more") }

        // A peer that is gone is said, and is not this end's failure.
        #expect(log.contains("Nothing reads the connection any more"))
        #expect(log.errors.isEmpty)

        // Sending again does nothing, and nothing waits.
        hand.transport.send(pattern(100))

        await hand.transport.drained()

        DescriptorPipes.write([7], to: hand.toTransport)
        close(hand.toTransport)

        #expect(await everything(from: hand.transport) == [4, 5, 6, 7])

        hand.transport.close()
    }

    // MARK: Descriptors

    /// Transports made and closed in the middle of sending and receiving close both
    /// of their descriptors, each time: the peer reads the end on one pipe, and
    /// cannot write to the other any more.
    @Test func transportsClosedUnderLoadCloseTheirDescriptors() async {
        let before = DescriptorPipes.openCount
        var closedForWriting = 0
        var closedForReading = 0

        for _ in 0..<200 {
            let hand = byHand()

            hand.transport.send(pattern(100 << 10))
            DescriptorPipes.write(pattern(1 << 10), to: hand.toTransport)
            hand.transport.close()

            if await DescriptorPipes.readToEnd(of: hand.fromTransport, timeout: .seconds(5)).ended {
                closedForWriting += 1
            }

            await waitUntil(timeout: .seconds(5)) {
                DescriptorPipes.write([1], to: hand.toTransport) < 0 && errno == EPIPE
            }

            if DescriptorPipes.write([1], to: hand.toTransport) < 0, errno == EPIPE {
                closedForReading += 1
            }

            hand.closeBoth()
        }

        #expect(closedForWriting == 200)
        #expect(closedForReading == 200)

        // Other tests open and close files meanwhile, so this is not exact. A
        // transport that kept its descriptors would leave four hundred open.
        #expect(DescriptorPipes.openCount < before + 100)
    }

    // MARK: Over one socket

    /// A transport over one of two connected sockets, and the other socket, which
    /// the test reads and writes by hand.
    private func socketByHand(log: LogLines = LogLines()) throws -> (transport: DescriptorTransport, hand: Int32) {
        let (first, second) = DescriptorPipes.socketPair()

        return (try #require(DescriptorTransport(socket: first, log: log.log)), second)
    }

    @Test func thousandSmallSendsArriveInOrderOverASocketBothWays() async {
        let (first, second) = DescriptorPipes.socketTransports()

        let expected = (0..<1000).flatMap { number -> [UInt8] in
            [UInt8(truncatingIfNeeded: number), UInt8(truncatingIfNeeded: number >> 8), 255]
        }

        for number in 0..<1000 {
            let piece = [UInt8(truncatingIfNeeded: number), UInt8(truncatingIfNeeded: number >> 8), 255]

            first.send(piece)
            second.send(piece)
        }

        first.close()

        #expect(await everything(from: second) == expected)

        second.close()

        // The first end stopped receiving when it closed: what had arrived by then
        // is the start of what was sent to it, which may be nothing, and nothing
        // follows it.
        let arrived = await everything(from: first)

        #expect(expected.starts(with: arrived))
    }

    /// The end is read by the peer only once both of the transport's descriptors
    /// are closed, the one it reads and the duplicate it writes to: which is after
    /// what waited was written, as with two pipes.
    @Test func whatWasSentOverASocketBeforeClosingStillArrivesAndThenTheEnd() async throws {
        let (transport, hand) = try socketByHand()
        let sent = pattern(1 << 20)

        transport.send(sent)
        transport.close()
        transport.send([1])

        let (arrived, ended) = await DescriptorPipes.readToEnd(of: hand)

        #expect(arrived == sent)
        #expect(ended)

        close(hand)
    }

    @Test func fourMegabytesArriveWholeOverASocketAtAPeerThatReadsSlowly() async throws {
        let (transport, hand) = try socketByHand()
        let sent = pattern(4 << 20)
        var arrived: [UInt8] = []

        transport.send(sent)

        while arrived.count < sent.count {
            let part = await DescriptorPipes.read(8 << 10, from: hand, timeout: .seconds(5))

            guard !part.isEmpty else {
                break
            }

            arrived += part

            if arrived.count % (512 << 10) == 0 {
                try? await Task.sleep(for: .milliseconds(1))
            }
        }

        #expect(arrived.count == sent.count)
        #expect(arrived == sent)

        transport.close()
        close(hand)
    }

    @Test func peerThatClosesItsSocketEndsWhatIsReceived() async throws {
        let (transport, hand) = try socketByHand()

        DescriptorPipes.write([7, 8, 9], to: hand)
        close(hand)

        #expect(await everything(from: transport) == [7, 8, 9])

        transport.close()
    }

    /// Writing to a socket whose peer is gone raises SIGPIPE as writing to a pipe
    /// does, and the transport asks otherwise on the duplicate it writes to.
    @Test func peerThatIsGoneEndsWritingOverASocketAndNotTheProcess() async throws {
        let log = LogLines()
        let (transport, hand) = try socketByHand(log: log)

        DescriptorPipes.write([4, 5, 6], to: hand)
        close(hand)

        transport.send(pattern(100))

        await transport.drained()
        await waitUntil { log.contains("Nothing reads the connection any more") }

        #expect(log.contains("Nothing reads the connection any more"))
        #expect(log.errors.isEmpty)
        #expect(await everything(from: transport) == [4, 5, 6])

        transport.send(pattern(100))

        await transport.drained()

        transport.close()
    }

    /// Transports over sockets, made and closed in the middle of sending and
    /// receiving, close the socket and its duplicate each time: the peer reads the
    /// end, which it does only once both are closed.
    @Test func socketTransportsClosedUnderLoadCloseBothDescriptors() async throws {
        let before = DescriptorPipes.openCount
        var ended = 0

        for _ in 0..<200 {
            let (transport, hand) = try socketByHand()

            transport.send(pattern(100 << 10))
            DescriptorPipes.write(pattern(1 << 10), to: hand)
            transport.close()

            if await DescriptorPipes.readToEnd(of: hand, timeout: .seconds(5)).ended {
                ended += 1
            }

            close(hand)
        }

        #expect(ended == 200)

        // Not exact, for the reason the same test over pipes gives.
        #expect(DescriptorPipes.openCount < before + 100)
    }

    @Test func descriptorThatCannotBeDuplicatedMakesNoTransport() {
        let log = LogLines()

        #expect(DescriptorTransport(socket: -1, log: log.log) == nil)
        #expect(log.hasError("could not be duplicated"))
    }
}
