//
//  ProgramCore+Ending.swift
//  Zutto
//

internal import NIOCore
internal import NIOSSH

/// A program's end: its input closed here, who asks how it ended, and what is answered.
extension ProgramCore {
    /// Ends the program's input behind what was sent. A program that keeps its
    /// channel after that is cut off, whether anybody asks about it or not. One whose
    /// status the machine has said is let go of at once: its output is not read any
    /// more, so nothing is left to wait for, and its channel is not held meanwhile.
    func closeInput() {
        guard let context, end == nil, !isInputClosed else {
            return
        }

        isInputClosed = true
        context.close(mode: .output, promise: nil)

        guard saidByTheMachine == nil else {
            finish()

            return
        }

        closeWatch = context.eventLoop.assumeIsolated().scheduleTask(in: TimeAmount(limits.closing)) {
            self.finish()
        }
    }

    /// The machine said how the program ended. One that was closed here is over with
    /// that, whatever keeps its channel open.
    func machineSaidTheEnd() {
        if isInputClosed {
            finish()
        }
    }

    func end(within limit: Duration) -> EventLoopFuture<SSHProgramEnd> {
        let loop = started.futureResult.eventLoop

        if let end {
            return loop.makeSucceededFuture(end)
        }

        let id = nextAsker
        let promise = loop.makePromise(of: SSHProgramEnd.self)

        let tooLate = loop.assumeIsolated().scheduleTask(in: TimeAmount(limit)) {
            guard let asker = self.askers.removeValue(forKey: id) else {
                return
            }

            asker.promise.succeed(self.whileItsChannelIsOpen())
        }

        nextAsker += 1
        askers[id] = (promise, tooLate)

        return promise.futureResult
    }

    /// The program is over for this side: its channel closed, or it was cut off
    /// here. Whoever waits is answered, and the channel goes if it is still there.
    func finish() {
        guard end == nil else {
            return
        }

        let end = howItEnded()

        self.end = end
        arrivals.finish()
        writeWatch?.cancel()
        closeWatch?.cancel()

        if !isStartSettled {
            isStartSettled = true
            started.fail(startTrouble(of: fault ?? ChannelError.eof))
        }

        let waiting = askers.values

        askers = [:]

        for asker in waiting {
            asker.limit.cancel()
            asker.promise.succeed(end)
        }

        answerDrains()
        context?.close(promise: nil)
        context = nil
    }

    /// What is said of a program whose channel is still open when the asker's limit
    /// runs out. One that was not closed here has not ended yet, whatever the machine
    /// said so far: its output may go on. One that was closed here and whose status
    /// the machine has not said was closed here, which does not say that it runs on.
    private func whileItsChannelIsOpen() -> SSHProgramEnd {
        guard shared.isClosed || fate.isClosedHere else {
            return .notYet
        }

        return saidByTheMachine ?? .closedHere
    }

    /// The status or the signal the machine said, if it did.
    var saidByTheMachine: SSHProgramEnd? {
        status.map { .exited($0) } ?? signal.map { .signalled($0) }
    }

    /// After a close here the program's own status counts when it came, and nothing
    /// else: a channel that this side closed is no connection that went. Otherwise
    /// what cut it off here comes first, as the machine's word on a program that was
    /// ended for it says nothing of the bytes it missed.
    func howItEnded() -> SSHProgramEnd {
        let said = saidByTheMachine

        if shared.isClosed {
            return said ?? .closedHere
        }

        if let cutOff {
            return .cutOff(cutOff)
        }

        if let said {
            return said
        }

        if fate.isClosedHere {
            return .closedHere
        }

        if let end = fate.end {
            return .cutOff(.linkEnded(end))
        }

        return .noStatus
    }
}
