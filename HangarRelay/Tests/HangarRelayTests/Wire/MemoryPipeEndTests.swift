//
//  MemoryPipeEndTests.swift
//  HangarTests
//

import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

struct MemoryPipeEndTests {
    /// Everything an end receives until its stream ends.
    private func everything(from end: MemoryPipeEnd) async -> [[UInt8]] {
        var chunks: [[UInt8]] = []

        for await chunk in end.received {
            chunks.append(chunk)
        }

        return chunks
    }

    @Test func whatOneEndSendsTheOtherReceivesInOrder() async {
        let (window, session) = MemoryPipeEnd.pair()

        for number in 0..<100 {
            window.send([UInt8(number), 255])
        }

        window.close()

        #expect(await everything(from: session) == (0..<100).map { [UInt8($0), 255] })
    }

    @Test func eachEndReceivesOnlyWhatTheOtherSent() async {
        let (window, session) = MemoryPipeEnd.pair()

        window.send([1])
        session.send([2])
        window.send([3])
        session.close()

        #expect(await everything(from: session) == [[1], [3]])
        #expect(await everything(from: window) == [[2]])
    }

    /// The end that closes has said its last, and that still arrives.
    @Test func whatWasSentBeforeTheEndStillArrives() async {
        let (window, session) = MemoryPipeEnd.pair()

        window.send([1, 2, 3])
        window.send([4])
        window.close()

        #expect(await everything(from: session) == [[1, 2, 3], [4]])
    }

    @Test(arguments: [true, false])
    func closingEitherEndEndsBothStreams(windowCloses: Bool) async {
        let (window, session) = MemoryPipeEnd.pair()

        if windowCloses {
            window.close()
        } else {
            session.close()
        }

        // Had a stream gone on, the test would not get past these.
        #expect(await everything(from: window).isEmpty)
        #expect(await everything(from: session).isEmpty)
    }

    @Test(arguments: [true, false])
    func whatIsSentAfterTheEndIsDropped(windowCloses: Bool) async {
        let (window, session) = MemoryPipeEnd.pair()

        window.send([1])

        if windowCloses {
            window.close()
        } else {
            session.close()
        }

        window.send([2])
        session.send([3])

        #expect(await everything(from: session) == [[1]])
        #expect(await everything(from: window).isEmpty)
    }

    @Test func closingTwiceIsClosingOnce() async {
        let (window, session) = MemoryPipeEnd.pair()

        window.close()
        window.close()
        session.close()

        #expect(await everything(from: session).isEmpty)
    }

    @Test func nothingIsNotSent() async {
        let (window, session) = MemoryPipeEnd.pair()

        window.send([])
        window.send([7])
        window.close()

        #expect(await everything(from: session) == [[7]])
    }

    /// An end that is waiting for the next chunk gets it when it is sent.
    @Test func readerThatWaitsIsHandedWhatComesLater() async {
        let (window, session) = MemoryPipeEnd.pair()

        let reading = Task {
            await everything(from: session)
        }

        await Task.yield()

        window.send([9])
        window.close()

        #expect(await reading.value == [[9]])
    }
}
