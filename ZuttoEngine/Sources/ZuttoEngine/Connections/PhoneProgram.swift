//
//  PhoneProgram.swift
//  ZuttoEngine
//

internal import Synchronization
internal import ZuttoClient
internal import ZuttoProtocol
internal import ZuttoSSH

/// A program on a machine as the phone runs it: in a channel of the machine's link.
/// It is its own transport, the program's standard input and output, and how
/// `ZuttoSSH` says it ended is answered in the shared library's words
/// (`RemoteEnding.of`).
///
/// Whoever was handed it, or its transport, holds it, and its link holds it weakly
/// (`LinkRiders`): one that nobody holds any more is closed. It rides its link until
/// it said how it ended. One that was closed here or let go of is waited for that
/// long too, within `SSHLimits.closing`: that the last it was sent has left this
/// side does not say that it arrived, and a link that is closed right behind it can
/// lose the end of it. The machine's word of the program's end says that it was read;
/// without it, what the program was sent may still be on its way, and its link is in
/// doubt (`LinkRiders`). A link that no program rides is let go after a while.
nonisolated final class PhoneProgram: MachineProgram, WireTransport {
    private let program: any SSHProgram
    private let riders: LinkRiders
    private let number: Int
    private let closing: Duration
    private let whenDone: Mutex<(@Sendable (_ isUnheard: Bool) -> Void)?>

    /// - Parameters:
    ///   - number: The number it rides its link under.
    ///   - closing: How long a program that was closed here has to say how it ended.
    ///   - whenDone: Called once, from any thread, when it rides no more, with
    ///     whether it was closed here and the machine did not say that it is over.
    init(
        _ program: any SSHProgram,
        riding riders: LinkRiders,
        as number: Int,
        closing: Duration,
        whenDone: @escaping @Sendable (_ isUnheard: Bool) -> Void
    ) {
        self.program = program
        self.riders = riders
        self.number = number
        self.closing = closing
        self.whenDone = Mutex(whenDone)
    }

    deinit {
        settle()
    }

    var transport: any WireTransport {
        self
    }

    var received: AsyncStream<[UInt8]> {
        program.received
    }

    func send(_ bytes: [UInt8]) {
        program.send(bytes)
    }

    func close() {
        program.close()
        settle()
    }

    func drained() async {
        await program.drained()
    }

    func ending(within limit: Duration) async -> (how: RemoteEnding, said: String) {
        let end = await program.ended(within: limit)

        // One that has not ended rides on, until it is closed or let go of.
        if end != .notYet, let tell = taken() {
            riders.done(number)
            tell(false)
        }

        return RemoteEnding.of(end, said: program.said)
    }

    /// Closed here or let go of, it rides until the last it was sent has left and the
    /// machine said how it ended, or did not within the time a closed program has.
    private func settle() {
        guard let tell = taken() else {
            return
        }

        let settling = Task { [program, riders, number, closing] in
            // One that was let go of is closed here, as this keeps it meanwhile.
            program.close()

            await program.drained()

            let end = await program.ended(within: closing)

            riders.done(number, isHeard: end.isTheMachinesWord)
            tell(!end.isTheMachinesWord)
        }

        riders.settles(number, in: settling)
    }

    /// What tells that it rides no more, handed out once.
    private func taken() -> (@Sendable (Bool) -> Void)? {
        whenDone.withLock { whenDone in
            defer { whenDone = nil }

            return whenDone
        }
    }
}
