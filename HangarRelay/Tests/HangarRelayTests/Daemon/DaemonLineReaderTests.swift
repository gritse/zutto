//
//  DaemonLineReaderTests.swift
//  HangarRelayTests
//

import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Many lines on one connection, as the agent's socket carries them: in whatever
/// pieces they arrive, each whole, with a limit that can be raised.
@MainActor
struct DaemonLineReaderTests {
    private func received(_ chunks: [String]) -> AsyncStream<[UInt8]> {
        AsyncStream { continuation in
            for chunk in chunks {
                continuation.yield(Array(chunk.utf8))
            }

            continuation.finish()
        }
    }

    private func text(_ read: DaemonLine.Read) -> String? {
        guard case .line(let bytes) = read else {
            return nil
        }

        return String(decoding: bytes, as: UTF8.self)
    }

    @Test func linesAreReadOneAfterAnotherWhateverPiecesTheyArriveIn() async {
        var reader = DaemonLineReader(received(["{\"a\":1}\n{\"b\"", ":2}\n", "\n{\"c\":3}\n{\"d\""]))

        #expect(text(await reader.next()) == "{\"a\":1}")
        #expect(text(await reader.next()) == "{\"b\":2}")
        #expect(text(await reader.next()) == "")
        #expect(text(await reader.next()) == "{\"c\":3}")
        #expect(await reader.next() == .ended)
    }

    @Test func lineOverTheLimitIsTooLongWithoutWaitingForItsEnd() async {
        let (stream, continuation) = AsyncStream.makeStream(of: [UInt8].self)
        var reader = DaemonLineReader(stream, maxLength: 4)

        continuation.yield(Array("12345".utf8))

        #expect(await reader.next() == .tooLong)
    }

    /// A peer that sends faster than it is read is given up, with what it sent
    /// before still read.
    @Test func peerThatSendsMoreThanTheBacklogIsGivenUp() async {
        let (stream, continuation) = AsyncStream.makeStream(of: [UInt8].self)
        let overflowed = Flag()
        var reader = DaemonLineReader(stream, backlog: 8) {
            overflowed.raise()
        }

        continuation.yield(Array("1234\n".utf8))
        continuation.yield(Array("5678\n".utf8))

        await waitUntil(timeout: .seconds(60)) { overflowed.isRaised }

        #expect(overflowed.isRaised)
        #expect(text(await reader.next()) == "1234")
        #expect(await reader.next() == .ended)
    }

    @Test func backlogThatIsReadInTimeIsNoOverflow() async {
        let (stream, continuation) = AsyncStream.makeStream(of: [UInt8].self)
        let overflowed = Flag()
        var reader = DaemonLineReader(stream, backlog: 8) {
            overflowed.raise()
        }

        for number in 0..<20 {
            continuation.yield(Array("\(number % 10)\n".utf8))

            #expect(text(await reader.next()) == "\(number % 10)")
        }

        #expect(!overflowed.isRaised)
    }

    @Test func raisedLimitTakesALongerLine() async {
        let long = String(repeating: "x", count: DaemonLine.maxLength + 1)
        var reader = DaemonLineReader(received(["hi\n", long + "\n"]))

        #expect(text(await reader.next()) == "hi")

        reader.maxLength = DaemonLineReader.longLength

        #expect(text(await reader.next()) == long)
        #expect(DaemonLineReader.longLength == 1_048_576)
    }
}
