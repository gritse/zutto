//
//  PhoneConnections+Leaving.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoSSH

// What the app's leaving waits for before it says that every link is closed, and so
// before the time the system gave it is given back: each link, closed once what its
// programs were sent has left and those that were closed here said how they ended,
// and waited for until it ended; and each try that was under way, until it answered
// and a link it made ended. All of it has `ConnectionTimes.leaving`, counted from
// when the links are told to close; what is not done by then is given up.
//
// A link is closed in order only behind the machine's word. One that is in doubt,
// one whose time ran out, and one whose time the system ended is given up
// (`SSHLink.abort`): what was sent on it and the machine has not said it read is in
// doubt, and nothing of it leaves the phone any more, neither while the app is away
// nor when it is back. When the system ends the time, nothing is asked and nothing
// waited for but the reset itself (`SSHLink.abortNow`), as the app is halted next.

extension PhoneConnections {
    /// What a wait came to.
    private enum Step: Equatable {
        /// What a link's programs were sent has left, and those that were closed here
        /// said how they ended, or one of them ran out of its time, of which nothing
        /// is heard then.
        case sent(isHeard: Bool)

        /// The link ended, or the try answered.
        case over

        /// `ConnectionTimes.leaving` is over.
        case late
    }

    /// A link the app let go of: it is closed once what its programs were sent has
    /// left this side and the machine said of those that were closed here how they
    /// ended, so that it closes behind the machine's word and not over what the
    /// machine has not read yet. A link in doubt, as one without the machine's word
    /// of one of those programs, is given up, and so is any when the time is over or
    /// the system ends it. Either way it is done with once it ended: the system was
    /// told to close it by then, or has reset it, before the app says that it is
    /// done.
    func wait(for link: (link: any SSHLink, riders: LinkRiders, ended: AsyncStream<Void>)) {
        let limit = limit()

        add(Leaving(endNow: { link.link.abortNow() }, isATryUnderWay: { false }) {
            let (steps, step) = AsyncStream.makeStream(of: Step.self)

            let draining = Task {
                step.yield(.sent(isHeard: await link.riders.whenSent()))
            }

            let ending = Task {
                for await _ in link.ended {}

                step.yield(.over)
            }

            let late = Task {
                await limit()
                step.yield(.late)
            }

            var isOver = false
            var isGivenUp = false

            // Until the link ended, in order or given up: the app says that it is
            // done only then, so that the system does not halt it with a reset
            // still to make, which would leave the system sending what it holds. A
            // link that was given up says its end once it was reset.
            for await next in steps {
                if next == .over {
                    isOver = true

                    break
                }

                // The link is in doubt, or the time ran out: whatever it still holds
                // stays on the phone.
                if next == .sent(isHeard: true), !isGivenUp {
                    link.link.close()
                } else if !isGivenUp {
                    isGivenUp = true
                    link.link.abort()
                }
            }

            draining.cancel()
            ending.cancel()
            late.cancel()

            // This wait was given up, as the system ended the app's time, which
            // has reset the link already.
            if !isOver {
                link.link.abort()
            }
        })
    }

    /// A try that was under way when the app was left: it is done with once it
    /// answered, and a link it made ended. One that has not answered when the time is
    /// over is cut (`PhoneConnection.cut`).
    func wait(for attempt: Task<PhoneConnection.Attempt, Never>, of connection: PhoneConnection) {
        let limit = limit()

        add(Leaving(endNow: { connection.cut(attempt) }, isATryUnderWay: { connection.trying?.task == attempt }) {
            let (steps, step) = AsyncStream.makeStream(of: Step.self)

            let answering = Task {
                _ = await attempt.value
                step.yield(.over)
            }

            let late = Task {
                await limit()
                step.yield(.late)
            }

            var isAnswered = false

            for await next in steps {
                isAnswered = next == .over

                break
            }

            answering.cancel()
            late.cancel()

            // Not when this wait was given up, as the app came back or its time ended.
            if !isAnswered, !Task.isCancelled {
                connection.cut(attempt)
            }
        })
    }

    /// Begins the waits, when the links are told to close, and says so when nothing
    /// is left to wait for.
    func closeLinks() {
        for number in leaving.keys.sorted() {
            guard let waited = leaving[number], waited.waiting == nil else {
                continue
            }

            leaving[number]?.waiting = Task {
                await waited.wait()

                if self.leaving.removeValue(forKey: number) != nil {
                    self.sayWhenAllAreClosed()
                }
            }
        }

        sayWhenAllAreClosed()
    }

    /// Ends at once what the leaving still waits for, as the system says that the
    /// app's time is over: a link is given up, and a try is cut. Each link is reset
    /// before this returns, as the time is given back right behind it and the app
    /// may be halted then.
    func closeLinksNow() {
        let waited = leaving

        leaving = [:]

        for number in waited.keys.sorted() {
            waited[number]?.waiting?.cancel()
            waited[number]?.endNow()
        }

        sayWhenAllAreClosed()
    }

    /// The app came back: the tries its leaving waited for that are still under way
    /// go on as the return's own. One that answered meanwhile, with a link that was
    /// closed again, is waited for until that link ended, as any link is.
    func letTriesBe() {
        let tries = leaving.filter { $0.value.isATryUnderWay() }

        guard !tries.isEmpty else {
            return
        }

        for (number, waited) in tries {
            leaving[number] = nil
            waited.waiting?.cancel()
        }

        sayWhenAllAreClosed()
    }

    private func add(_ waited: Leaving) {
        left += 1
        leaving[left] = waited
    }

    private func sayWhenAllAreClosed() {
        if leaving.isEmpty {
            onAction(.linksClosed)
        }
    }

    /// What returns once `ConnectionTimes.leaving` is over.
    private func limit() -> () async -> Void {
        { [timing = services.timing, leaving = services.times.leaving] in
            try? await timing.sleep(for: leaving)
        }
    }
}
