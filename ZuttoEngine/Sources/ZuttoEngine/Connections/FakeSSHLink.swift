//
//  FakeSSHLink.swift
//  ZuttoEngine
//

internal import Synchronization
internal import ZuttoSSH

/// A connection a fake machine handed out. A test says what the network says of it,
/// how it answers a proof and what comes of each program that is run on it; it keeps
/// what it was asked, and says whether it was ended, and whether it was given up. It
/// has no clock: a limit it is handed is only kept, and a test plays what happens when
/// one runs out.
nonisolated final class FakeSSHLink: SSHLink {
    /// What comes of a program that is asked to run.
    enum Run: Sendable {
        /// It runs.
        case program

        /// It does not, and why.
        case trouble(SSHTrouble)
    }

    private struct Play {
        var isClosed = false
        var isGivenUp = false
        var isGivenUpAtOnce = false

        /// Why it is over, once it is: closed here, or as the test said.
        var end: SSHLinkEnd?

        /// Whether a close does not end it until the test says so (`end()`), as a
        /// close that has not left the phone yet.
        var holdsItsEnd = false

        /// Whether what the network says of it is kept back until the test says so
        /// (`tellHeld()`), and what was said meanwhile.
        var holdsItsEvents = false
        var heldEvents: [SSHLinkEvent] = []

        /// Whether a proof that waits when the connection ends is answered only when
        /// the test says so (`prove`).
        var holdsItsProofs = false

        /// The limit of each proof that was asked, in order, and those not answered yet.
        var proofs: [Duration] = []

        /// How often it was asked for a reply of its own.
        var asked = 0
        var proving: [CheckedContinuation<Bool, Never>] = []

        /// What the proofs asked next answer, before any is held.
        var proofAnswers: [Bool] = []

        /// When the machine was heard last, as the test says it.
        var heard: ContinuousClock.Instant?

        /// What every proof answers that no other answer waits for, or `nil` for
        /// proofs that are held until one is given.
        var standingProof: Bool?

        /// Each line that was asked to run with its limit, in order, and those not
        /// answered yet.
        var ran: [(line: String, limit: Duration)] = []
        var running: [CheckedContinuation<Run, Never>] = []

        /// What the programs asked next come to. Without one a program runs.
        var runAnswers: [Run] = []
        var holdsRuns = false

        var programs: [FakeSSHProgram] = []

        /// What plays each program that runs, by the line it was run with.
        var playing: (@Sendable (String, FakeSSHProgram) -> Void)?
    }

    let events: AsyncStream<SSHLinkEvent>

    private let telling: AsyncStream<SSHLinkEvent>.Continuation
    private let play = Mutex(Play())

    private let made = ContinuousClock.now

    init() {
        (events, telling) = AsyncStream.makeStream(of: SSHLinkEvent.self)
    }

    var heard: ContinuousClock.Instant {
        play.withLock { $0.heard } ?? made
    }

    /// Something arrives from the machine at this moment of the test's time.
    func hears(at moment: ContinuousClock.Instant) {
        play.withLock { $0.heard = moment }
    }

    /// Whether it was ended here, in order or given up.
    var isClosed: Bool {
        play.withLock { $0.isClosed }
    }

    /// Whether it was given up (`abort()` or `abortNow()`), so that nothing more of
    /// it is sent.
    var isGivenUp: Bool {
        play.withLock { $0.isGivenUp }
    }

    /// Whether it was given up with no time left (`abortNow()`), which is over when
    /// it returns.
    var isGivenUpAtOnce: Bool {
        play.withLock { $0.isGivenUpAtOnce }
    }

    /// The limit of each proof that was asked, in order.
    var proofs: [Duration] {
        play.withLock { $0.proofs }
    }

    /// How many proofs wait for their answer.
    var proving: Int {
        play.withLock { $0.proving.count }
    }

    /// Each line that was asked to run, with its limit, in order.
    var ran: [(line: String, limit: Duration)] {
        play.withLock { $0.ran }
    }

    /// How many programs wait to be started.
    var running: Int {
        play.withLock { $0.running.count }
    }

    /// The programs that run or ran, in order.
    var programs: [FakeSSHProgram] {
        play.withLock { $0.programs }
    }

    /// Plays what the network says of the connection. Its end is the last event: it
    /// ends every program on it, a proof that waits is not answered any more, a
    /// program that waits to start does not, and none is run afterwards.
    func tell(_ event: SSHLinkEvent) {
        guard case .ended(let end) = event else {
            say(event)

            return
        }

        let (isFirst, proving, running, programs) = play.withLock { play in
            let isFirst = play.end == nil
            let proving = play.holdsItsProofs ? [] : play.proving
            let running = play.running

            play.end = play.end ?? end
            play.running = []

            if !play.holdsItsProofs {
                play.proving = []
            }

            return (isFirst, proving, running, play.programs)
        }

        guard isFirst else {
            return
        }

        say(event)

        for proof in proving {
            proof.resume(returning: false)
        }

        for run in running {
            run.resume(returning: .trouble(.ended(end)))
        }

        for program in programs {
            program.end(.cutOff(.linkEnded(end)))
        }
    }

    /// Says an event, the connection's end as its last, or keeps it back while the
    /// test holds the events.
    private func say(_ event: SSHLinkEvent) {
        let isHeld = play.withLock { play in
            if play.holdsItsEvents {
                play.heldEvents.append(event)
            }

            return play.holdsItsEvents
        }

        guard !isHeld else {
            return
        }

        telling.yield(event)

        if case .ended = event {
            telling.finish()
        }
    }

    /// From now on what the network says of the connection is heard only when the
    /// test says so (`tellHeld()`), while its proofs and its programs are answered
    /// at once: the connection's end and what it does to whoever rides it are told
    /// on different ways, and either can be heard first.
    func holdItsEvents() {
        play.withLock { $0.holdsItsEvents = true }
    }

    /// What the network said meanwhile is heard now, in order, and from now on at once.
    func tellHeld() {
        let held = play.withLock { play in
            defer {
                play.heldEvents = []
                play.holdsItsEvents = false
            }

            return play.heldEvents
        }

        for event in held {
            say(event)
        }
    }

    /// From now on a proof that waits when the connection ends is answered only when
    /// the test says so (`prove`): the other order of the two.
    func holdItsProofs() {
        play.withLock { $0.holdsItsProofs = true }
    }

    /// From now on a close does not end the connection until `end()`.
    func holdItsEnd() {
        play.withLock { $0.holdsItsEnd = true }
    }

    /// The connection that was closed here has ended.
    func end() {
        let isOver = play.withLock { play in
            defer { play.end = play.end ?? .closedHere }

            return play.end != nil
        }

        if !isOver {
            say(.ended(.closedHere))
        }
    }

    /// Answers for the proofs that are asked next, one each. Without one a proof is
    /// held until `prove` answers it.
    func willProve(_ answers: Bool...) {
        play.withLock { $0.proofAnswers += answers }
    }

    /// From now on every proof that no other answer waits for is answered so at
    /// once, as by a machine that is there, or with `nil` held again: for a played
    /// machine that nobody answers for by hand.
    func proveAlways(_ answer: Bool?) {
        play.withLock { $0.standingProof = answer }
    }

    /// Answers the proof that waits longest, or the next one that is asked when none
    /// waits: whether the machine answered in time. A proof is asked a moment after
    /// the doubt that begins it.
    func prove(_ answer: Bool) {
        let proving: CheckedContinuation<Bool, Never>? = play.withLock { play in
            guard !play.proving.isEmpty else {
                play.proofAnswers.append(answer)

                return nil
            }

            return play.proving.removeFirst()
        }

        proving?.resume(returning: answer)
    }

    /// Has every program that runs from now on played: for a test whose machine has
    /// a program that answers, as its agent. It is handed the line the program was
    /// run with, and the program as it starts.
    func play(_ playing: @escaping @Sendable (String, FakeSSHProgram) -> Void) {
        play.withLock { $0.playing = playing }
    }

    /// What the programs asked next come to, one each.
    func willRun(_ answers: Run...) {
        play.withLock { $0.runAnswers += answers }
    }

    /// Holds every program that is asked to run from now on, until `start` answers it.
    func holdRuns() {
        play.withLock { $0.holdsRuns = true }
    }

    /// Answers the program that waits longest to be started, or the next one that is
    /// asked to run when none waits.
    func start(_ answer: Run) {
        let running: CheckedContinuation<Run, Never>? = play.withLock { play in
            guard !play.running.isEmpty else {
                play.runAnswers.append(answer)

                return nil
            }

            return play.running.removeFirst()
        }

        running?.resume(returning: answer)
    }

    func run(_ command: String, within limit: Duration) async throws(SSHTrouble) -> any SSHProgram {
        let answer = await withCheckedContinuation { (continuation: CheckedContinuation<Run, Never>) in
            let answer: Run? = play.withLock { play in
                play.ran.append((command, limit))

                if play.isClosed || play.end != nil {
                    return .trouble(.ended(play.end ?? .closedHere))
                }

                if !play.runAnswers.isEmpty {
                    return play.runAnswers.removeFirst()
                }

                if play.holdsRuns {
                    play.running.append(continuation)

                    return nil
                }

                return .program
            }

            if let answer {
                continuation.resume(returning: answer)
            }
        }

        switch answer {
        case .program:
            let program = FakeSSHProgram()

            let (isClosed, playing) = play.withLock { play in
                play.programs.append(program)

                return (play.isClosed, play.playing)
            }

            if isClosed {
                program.linkClosedHere()
            } else {
                playing?(command, program)
            }

            // Nobody waits for a program whose asker went away: it is closed again.
            guard !Task.isCancelled else {
                program.close()

                throw .cancelled
            }

            return program

        case .trouble(let trouble):
            throw trouble
        }
    }

    /// Answered as a proof is, and counted apart from those.
    func answers(silence: Duration, within limit: Duration) async -> Bool {
        play.withLock { $0.asked += 1 }

        return await proves(within: silence)
    }

    /// How often it was asked for a reply of its own (`answers`).
    var asked: Int {
        play.withLock { $0.asked }
    }

    func proves(within limit: Duration) async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let answer: Bool? = play.withLock { play in
                play.proofs.append(limit)

                if play.isClosed || play.end != nil {
                    return false
                }

                if !play.proofAnswers.isEmpty {
                    return play.proofAnswers.removeFirst()
                }

                if let standing = play.standingProof {
                    return standing
                }

                play.proving.append(continuation)

                return nil
            }

            if let answer {
                continuation.resume(returning: answer)
            }
        }
    }

    /// Ends the connection and every program on it, which its events say as their
    /// last. A proof that waits is not answered by the machine any more, and a
    /// program that waits to start does not.
    func close() {
        end(givenUp: false)
    }

    /// Gives the connection up: it ends as by a close, at once also when a close in
    /// order does not end it until the test says so, as nothing of it is left on
    /// the phone to wait for.
    func abort() {
        end(givenUp: true)
    }

    func abortNow() {
        play.withLock { $0.isGivenUpAtOnce = true }
        end(givenUp: true)
    }

    private func end(givenUp: Bool) {
        let (proving, running, programs, endsNow) = play.withLock { play in
            defer {
                play.proving = []
                play.running = []
            }

            let endsNow = play.end == nil && (givenUp || !play.holdsItsEnd)

            play.isClosed = true
            play.isGivenUp = play.isGivenUp || givenUp

            if endsNow {
                play.end = .closedHere
            }

            return (play.proving, play.running, play.programs, endsNow)
        }

        if endsNow {
            say(.ended(.closedHere))
        }

        for proof in proving {
            proof.resume(returning: false)
        }

        for run in running {
            run.resume(returning: .trouble(.ended(.closedHere)))
        }

        for program in programs {
            program.linkClosedHere()
        }
    }
}
