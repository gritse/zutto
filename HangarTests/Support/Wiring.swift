//
//  Wiring.swift
//  HangarTests
//

@testable import Hangar

/// How the session protocol's bytes travel between a window and a session in a test.
nonisolated enum Wiring: Sendable, CustomStringConvertible {
    /// Over a pipe in memory, which hands on what it is given.
    case whole

    /// Over a pipe in memory that cuts everything into pieces of this many bytes.
    case pieces(Int)

    /// Over two real pipes, as with a session in a process of its own.
    case descriptors

    /// The ways the tests of the whole protocol run each case.
    static let all: [Wiring] = [.whole, .pieces(1), .pieces(7), .descriptors]

    var description: String {
        switch self {
        case .whole: "whole"
        case .pieces(let size): "in pieces of \(size)"
        case .descriptors: "over descriptors"
        }
    }

    /// The two ends of a new connection of this kind.
    func transports() -> (window: any WireTransport, session: any WireTransport) {
        switch self {
        case .whole:
            return MemoryPipeEnd.pair()

        case .pieces(let size):
            let (window, session) = MemoryPipeEnd.pair()

            return (ChoppedTransport(window, size: size), ChoppedTransport(session, size: size))

        case .descriptors:
            return DescriptorPipes.transports()
        }
    }
}
