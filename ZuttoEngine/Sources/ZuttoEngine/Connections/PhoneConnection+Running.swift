//
//  PhoneConnection+Running.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoSSH

// Running a program on the link, and counting the programs that ride it: a link no
// program has ridden for a while is let go.

extension PhoneConnection {
    /// Runs a line on the link, within `ConnectionTimes.run`.
    ///
    /// - Parameter number: The link whoever asks was told is there. When that is not
    ///   the link there is now, no program is run: the link is gone, and the next
    ///   `whenOpen` makes another.
    /// - Throws: `sessionsRefused` when the machine takes no more programs on the
    ///   link, which says nothing against the link; otherwise why no program runs. A
    ///   machine that did not answer in time puts the link in doubt, which is seen to
    ///   here.
    func run(_ line: String, onLink number: Int?) async throws(SessionLaunchError) -> PhoneProgram {
        guard !isOver else {
            throw .connectionOver
        }

        guard isThere else {
            throw .away
        }

        guard let number, let holding, holding.number == number else {
            throw .linkGone
        }

        // A program that is being started rides already.
        self.holding?.starting += 1
        rest()

        let program: any SSHProgram

        do throws(SSHTrouble) {
            program = try await holding.link.run(line, within: services.times.run)
        } catch {
            started(onLink: number)

            throw refusal(error, onLink: number)
        }

        // The link was taken out meanwhile, as the app was left: the program would
        // ride a link that is being closed.
        guard self.holding?.number == number else {
            program.close()

            throw isThere ? .linkGone : .away
        }

        let riders = holding.riders
        let rider = riders.number()

        let riding = PhoneProgram(program, riding: riders, as: rider, closing: services.limits.closing) { [weak self] isUnheard in
            Task { @MainActor in
                self?.rides(noMoreOnLink: number, unheard: isUnheard)
            }
        }

        riders.rides(riding, as: rider)
        started(onLink: number)

        // The machine runs programs again: what was said of one that was not run is
        // taken back.
        if notRun != nil {
            notRun = nil
            report(.ran)
        }

        return riding
    }

    /// Why no program runs, and what that means for the link. What the machine did
    /// with a link that is there is said as a program not run: the link's own phase
    /// does not tell it.
    private func refusal(_ trouble: SSHTrouble, onLink number: Int) -> SessionLaunchError {
        // The link was taken out meanwhile: nothing is said of it any more.
        guard holding?.number == number else {
            return isThere ? SessionLaunchError(trouble) : .away
        }

        switch trouble {
        // The machine takes no more programs on a link that works.
        case .channelRefused:
            say(notRun: trouble)

            return .sessionsRefused

        // The machine took the channel and not the command: the link answered.
        case .commandRefused:
            say(notRun: trouble)

        // The machine said nothing in time: the link may be one whose network is gone.
        case .programNotStarted:
            say(notRun: trouble)
            doubt(link: number)

        // The link is gone, which its events say too, a moment later.
        case .ended(let end):
            _ = takeOut()
            report(.ended(end))

        default:
            break
        }

        return SessionLaunchError(trouble)
    }

    private func say(notRun trouble: SSHTrouble) {
        notRun = trouble
        report(.notRun(trouble))
    }

    /// A program was started on the link, or was not.
    private func started(onLink number: Int) {
        guard holding?.number == number else {
            return
        }

        holding?.starting -= 1
        rest()
    }

    /// A program rides the link no more. One that was closed here without the
    /// machine's word that it is over puts the link in doubt: what it was sent may
    /// still be on the phone, or with a machine that stands still, so the link has
    /// to prove itself, and is given up if it does not.
    private func rides(noMoreOnLink number: Int, unheard isUnheard: Bool) {
        guard holding?.number == number else {
            return
        }

        if isUnheard {
            doubt(link: number)
        } else {
            rest()
        }
    }

    /// Lets the link go once nothing has ridden it for `ConnectionTimes.idle`,
    /// counted from now. While a program rides it or is being started, and while it
    /// is in doubt or being proven, nothing waits: a link in doubt is not closed in
    /// order.
    func rest() {
        holding?.resting?.cancel()
        holding?.resting = nil

        guard let holding, holding.starting == 0, holding.proving == nil, !holding.riders.isRidden, !holding.riders.isInDoubt else {
            return
        }

        let number = holding.number

        self.holding?.resting = Task { [timing = services.timing, idle = services.times.idle] in
            do {
                try await timing.sleep(for: idle)
            } catch {
                return
            }

            guard
                self.holding?.number == number, !Task.isCancelled,
                self.holding?.riders.isRidden == false, self.holding?.riders.isInDoubt == false
            else {
                return
            }

            self.takeOut()?.link.close()
            self.report(.rested)
        }
    }
}
