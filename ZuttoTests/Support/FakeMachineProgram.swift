//
//  FakeMachineProgram.swift
//  ZuttoTests
//

@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A program on a machine that a test plays (`FakeMachineConnection`): the test has
/// the machine's end of its input and output, on which it says what an agent or a
/// session would, and says how the program ended. A value: a copy is the same program.
struct FakeMachineProgram: MachineProgram {
    let transport: any WireTransport

    /// The machine's end of the program's input and output.
    let peer: MemoryPipeEnd

    private let endings: AsyncStream<(RemoteEnding, String)>
    private let ended: AsyncStream<(RemoteEnding, String)>.Continuation

    init() {
        let (window, machine) = MemoryPipeEnd.pair()

        transport = window
        peer = machine
        (endings, ended) = AsyncStream.makeStream(of: (RemoteEnding, String).self)
    }

    /// The program ends this way: its output ends, and whoever asks is told how.
    ///
    /// - Parameter said: What was said on standard error until then.
    func end(_ how: RemoteEnding, said: String = "") {
        ended.yield((how, said))
        ended.finish()
        peer.close()
    }

    /// The program's output ends and nothing says how the program did: an end not
    /// known in time.
    func endUnsaid() {
        peer.close()
    }

    func ending(within limit: Duration) async -> (how: RemoteEnding, said: String) {
        let endings = endings

        let ended = await TimeLimit.result(within: limit) {
            var said: (RemoteEnding, String)?

            for await ending in endings {
                said = ending

                break
            }

            return said
        }

        // Nothing in time, or nothing at all: not known.
        return (ended ?? nil) ?? (.unknown, "")
    }
}
