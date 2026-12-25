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
// when the links are told to close; what is not done by then is ended as it is.

extension PhoneConnections {
    /// What a wait came to.
    private enum Step {
        /// What a link's programs were sent has left, and those that were closed here
        /// said how they ended or ran out of their time.
        case sent

        /// The link ended, or the try answered.
        case over

        /// `ConnectionTimes.leaving` is over.
        case late
    }

    /// A link the app let go of: it is closed once what its programs were sent has
    /// left this side and the machine said of those that were closed here how they
    /// ended, so that it closes behind the machine's word and not over what the
    /// machine has not read yet. It is done with once it ended, so that the close
    /// itself has left the phone before the app says that it is done.
    func wait(for link: (link: any SSHLink, riders: LinkRiders, ended: AsyncStream<Void>)) {
        let limit = limit()

        add(Leaving(endNow: { link.link.close() }, isATryUnderWay: { false }) {
            let (steps, step) = AsyncStream.makeStream(of: Step.self)

            let draining = Task {
                await link.riders.whenSent()
                step.yield(.sent)
            }

            let ending = Task {
                for await _ in link.ended {}

                step.yield(.over)
            }

            let late = Task {
                await limit()
                step.yield(.late)
            }

            for await next in steps {
                if next == .sent {
                    link.link.close()
                } else {
                    break
                }
            }

            draining.cancel()
            ending.cancel()
            late.cancel()
            link.link.close()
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
    /// app's time is over.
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
