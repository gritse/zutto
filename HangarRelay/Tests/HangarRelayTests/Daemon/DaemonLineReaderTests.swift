//
//  DaemonLineReaderTests.swift
//  HangarRelayTests
//

import Testing
@testable import HangarRelay

/// Many lines on one connection, as the agent's socket carries them: in whatever
/// pieces they arrive, each whole, with a limit that can be raised.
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

    @Test func raisedLimitTakesALongerLine() async {
        let long = String(repeating: "x", count: DaemonLine.maxLength + 1)
        var reader = DaemonLineReader(received(["hi\n", long + "\n"]))

        #expect(text(await reader.next()) == "hi")

        reader.maxLength = DaemonLineReader.longLength

        #expect(text(await reader.next()) == long)
        #expect(DaemonLineReader.longLength == 1_048_576)
    }
}
