//
//  ChoppedTransport.swift
//  HangarTests
//

@testable import HangarRelay

/// A transport that sends everything in pieces of a few bytes, as a pipe or a socket
/// may deliver it: cut inside headers, inside messages and inside characters.
nonisolated final class ChoppedTransport: WireTransport {
    private let whole: any WireTransport

    /// How many bytes go in one piece.
    private let size: Int

    init(_ whole: any WireTransport, size: Int) {
        self.whole = whole
        self.size = size
    }

    var received: AsyncStream<[UInt8]> {
        whole.received
    }

    func send(_ bytes: [UInt8]) {
        var rest = bytes[...]

        while !rest.isEmpty {
            whole.send(Array(rest.prefix(size)))
            rest = rest.dropFirst(size)
        }
    }

    func close() {
        whole.close()
    }

    func drained() async {
        await whole.drained()
    }
}
