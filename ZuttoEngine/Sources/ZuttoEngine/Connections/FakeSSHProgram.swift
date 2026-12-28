//
//  FakeSSHProgram.swift
//  ZuttoEngine
//

internal import Synchronization
internal import ZuttoSSH

/// A program on a fake machine. A test says what it prints, what it wrote to its
/// standard error and how it ended, and holds back what it was sent to play a network
/// that carries slowly; it keeps what it was sent and whether it was closed. It has
/// no clock: asked how it ended, it answers at once what is known then, unless the
/// test holds its end back. Closed here, it ended with 0, as a program does whose
/// input ended, unless the test said another end or that the machine said none in
/// time (`holdItsEnd`, then `runOutOfTime`), for everyone who asks or for those
/// alone who gave it one limit (`runOutOfTime(of:)`).
nonisolated final class FakeSSHProgram: SSHProgram {
    private struct Play {
        var sent: [UInt8] = []
        var said = ""
        var isClosed = false
        var isLinkClosedHere = false
        var end: SSHProgramEnd?

        /// Whether what was sent has not left yet, and who waits for it to.
        var holdsWhatWasSent = false
        var draining: [CheckedContinuation<Void, Never>] = []

        /// The limit of each question about its end, in order.
        var asked: [Duration] = []

        /// Whether one that was closed here does not say how it ended until the test
        /// does (`end`, or `runOutOfTime`), and who waits for that.
        var holdsItsEnd = false
        var waitingForItsEnd: [(limit: Duration, asker: CheckedContinuation<Bool, Never>)] = []

        /// Whether it ends by itself, and whoever asks how it ended before that waits.
        var willEnd = false

        /// Whether the machine said nothing of its end in the time a closed program
        /// has: its end was held, and that time ran out.
        var saidNothingInTime = false

        /// Who hears what it is sent, for a test that plays a program which answers.
        var hearing: AsyncStream<[UInt8]>.Continuation?
    }

    let received: AsyncStream<[UInt8]>

    private let printing: AsyncStream<[UInt8]>.Continuation
    private let play = Mutex(Play())

    init() {
        (received, printing) = AsyncStream.makeStream(of: [UInt8].self)
    }

    /// Everything it was sent, in order.
    var sent: [UInt8] {
        play.withLock { $0.sent }
    }

    var said: String {
        play.withLock { $0.said }
    }

    /// Whether it was closed from this side.
    var isClosed: Bool {
        play.withLock { $0.isClosed }
    }

    /// Whether it ended: the test said how, or its connection was closed from this
    /// side.
    var hasEnded: Bool {
        play.withLock { $0.end != nil || $0.isLinkClosedHere }
    }

    /// The limit of each question about its end, in order.
    var asked: [Duration] {
        play.withLock { $0.asked }
    }

    /// How many wait for what was sent to leave.
    var draining: Int {
        play.withLock { $0.draining.count }
    }

    /// What the program is sent from now on, in order, until it ends or is closed:
    /// for a test that plays a program which answers, as a machine's agent does.
    /// One at a time hears it.
    func heard() -> AsyncStream<[UInt8]> {
        let (heard, hearing) = AsyncStream.makeStream(of: [UInt8].self)

        let isOver = play.withLock { play in
            play.hearing = hearing

            return play.isClosed || play.isLinkClosedHere || play.end != nil
        }

        if isOver {
            hearing.finish()
        }

        return heard
    }

    /// Plays the program writing to its standard output.
    func output(_ bytes: [UInt8]) {
        printing.yield(bytes)
    }

    /// Plays the program writing to its standard error.
    func complain(_ text: String) {
        play.withLock { $0.said += text }
    }

    /// Plays the program's end as the machine or the connection said it. The first
    /// end counts. Its output ends with it.
    func end(_ end: SSHProgramEnd) {
        let hearing = play.withLock { play in
            if play.end == nil {
                play.end = end
            }

            return play.hearing
        }

        hearing?.finish()
        printing.finish()
        drain()
        runOutOfTime()
    }

    /// From now on, once it was closed here and is asked how it ended, it answers
    /// only when the test said its end or that the asker's time ran out: a machine
    /// that takes its time to read what it was sent and to say how the program ended.
    func holdItsEnd() {
        play.withLock { $0.holdsItsEnd = true }
    }

    /// From now on whoever asks how it ended, while it is open here, is answered once it did:
    /// for a program that is played and ends by itself, as on a machine.
    func willSayItsEnd() {
        play.withLock { $0.willEnd = true }
    }

    /// How many wait to be told how it ended.
    var waitingForItsEnd: Int {
        play.withLock { $0.waitingForItsEnd.count }
    }

    /// The time of whoever asks how it ended ran out: they are answered what is
    /// known by now. Of one whose end was held, the machine said nothing in time.
    func runOutOfTime() {
        let waiting = play.withLock { play in
            defer { play.waitingForItsEnd = [] }

            if play.holdsItsEnd, play.end == nil {
                play.saidNothingInTime = true
            }

            play.holdsItsEnd = false

            return play.waitingForItsEnd
        }

        for waiting in waiting {
            waiting.asker.resume(returning: false)
        }
    }

    /// The time of those who asked how it ended with this limit ran out, while its
    /// channel is still open: they are answered that the machine said nothing, and
    /// whoever gave it longer waits on, as its end is still held.
    func runOutOfTime(of limit: Duration) {
        let late = play.withLock { play in
            let late = play.waitingForItsEnd.filter { $0.limit == limit }

            play.waitingForItsEnd.removeAll { $0.limit == limit }

            return late
        }

        for waiting in late {
            waiting.asker.resume(returning: true)
        }
    }

    /// How many wait to be told how it ended who gave it this limit.
    func waitingForItsEnd(within limit: Duration) -> Int {
        play.withLock { play in play.waitingForItsEnd.count { $0.limit == limit } }
    }

    /// Plays a network that carries slowly: what is sent from now on does not leave
    /// until `drain` says so.
    func holdWhatIsSent() {
        play.withLock { $0.holdsWhatWasSent = true }
    }

    /// What was sent has left.
    func drain() {
        let draining = play.withLock { play in
            defer { play.draining = [] }

            play.holdsWhatWasSent = false

            return play.draining
        }

        for waiting in draining {
            waiting.resume()
        }
    }

    /// Its connection was closed from this side.
    func linkClosedHere() {
        let hearing = play.withLock { play in
            play.isLinkClosedHere = true

            return play.hearing
        }

        hearing?.finish()
        printing.finish()
        drain()
        runOutOfTime()
    }

    func send(_ bytes: [UInt8]) {
        play.withLock { play in
            if !play.isClosed, play.end == nil {
                play.sent += bytes
                play.hearing?.yield(bytes)
            }
        }
    }

    func close() {
        let (hearing, holds) = play.withLock { play in
            play.isClosed = true

            return (play.hearing, play.holdsItsEnd)
        }

        hearing?.finish()
        printing.finish()

        // Whoever waited for its own end hears that it was closed.
        if !holds {
            runOutOfTime()
        }
    }

    func drained() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let holds = play.withLock { play in
                if play.holdsWhatWasSent {
                    play.draining.append(continuation)
                }

                return play.holdsWhatWasSent
            }

            if !holds {
                continuation.resume()
            }
        }
    }

    /// As `ZuttoSSH` promises it: after a close here, of the program or of its
    /// connection, the status when the machine said one, else `closedHere`, never a
    /// cut; and `notYet` for one that neither ended nor was closed. The played
    /// machine says 0 of a program that was closed here, unless the test had it say
    /// nothing in time, or its connection was closed here.
    func ended(within limit: Duration) async -> SSHProgramEnd {
        // Whether this asker's own time ran out while the end was held.
        let isLate = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let waits = play.withLock { play in
                play.asked.append(limit)

                guard play.end == nil, play.isClosed ? play.holdsItsEnd : play.willEnd && !play.isLinkClosedHere else {
                    return false
                }

                play.waitingForItsEnd.append((limit, continuation))

                return true
            }

            if !waits {
                continuation.resume(returning: false)
            }
        }

        return play.withLock { play in
            let wasClosedHere = play.isClosed || play.isLinkClosedHere

            switch play.end {
            case .exited, .signalled:
                return play.end ?? .notYet

            case nil where play.isLinkClosedHere || (play.isClosed && (play.saidNothingInTime || isLate)):
                return .closedHere

            case nil:
                return play.isClosed ? .exited(0) : .notYet

            case .some(let end):
                return wasClosedHere ? .closedHere : end
            }
        }
    }
}
