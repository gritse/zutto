//
//  LiveProgram.swift
//  Zutto
//

internal import NIOCore

/// A program in a channel of a connection. What it does is done on the connection's
/// event loop, by `ProgramCore`: this hands each call over to it. One that nobody
/// holds any more is closed, so that no program is left on a machine by being dropped.
final class LiveProgram: SSHProgram {
    let received: AsyncStream<[UInt8]>

    private let core: NIOLoopBound<ProgramCore>
    private let arrivals: Arrivals
    private let shared: ProgramShared
    private let loop: any EventLoop

    /// Made on the connection's event loop.
    init(core: ProgramCore, arrivals: Arrivals, shared: ProgramShared, loop: any EventLoop) {
        self.core = NIOLoopBound(core, eventLoop: loop)
        self.arrivals = arrivals
        self.shared = shared
        self.loop = loop

        received = AsyncStream(unfolding: { await arrivals.next() }, onCancel: { arrivals.stop() })
    }

    deinit {
        close()
    }

    var said: String {
        shared.said
    }

    func send(_ bytes: [UInt8]) {
        guard !shared.isClosed, !bytes.isEmpty else {
            return
        }

        loop.execute { [core] in
            core.value.send(bytes)
        }
    }

    func close() {
        guard shared.close() else {
            return
        }

        arrivals.stop()

        loop.execute { [core] in
            core.value.closeInput()
        }
    }

    func drained() async {
        let drained = loop.flatSubmit { [core] in
            core.value.whenDrained()
        }

        try? await drained.get()
    }

    func ended(within limit: Duration) async -> SSHProgramEnd {
        let end = loop.flatSubmit { [core] in
            core.value.end(within: limit)
        }

        return (try? await end.get()) ?? .notYet
    }
}
