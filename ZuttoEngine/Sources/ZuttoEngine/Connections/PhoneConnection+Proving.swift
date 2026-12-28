//
//  PhoneConnection+Proving.swift
//  ZuttoEngine
//

internal import ZuttoSSH

// A doubt ends nothing. It has the link proven, at once and without waiting for
// anybody to ask: a link that answers is kept, with every program on it, and only one
// that does not is ended. That one is given up (`SSHLink.abort`): what was typed into
// it is in doubt from then on, and nothing of it may reach the machine later, when
// the network is back or the machine runs on, and answer another question.
//
// A link that ended by itself does not prove itself either, and whoever rode it may
// doubt it before its end is heard here: its programs are cut off in the same
// moment, and the two are told on different ways. So a proof that failed says
// nothing by itself. The link is given up and asked how it ended, and its end, which
// is decided once, by the link, tells the two apart whichever was heard first: one
// that ended here, as it was given up, did not prove itself, and one that the machine
// or the network had ended before is told as that end.

extension PhoneConnection {
    /// Something that rode a link got no answer.
    ///
    /// - Parameter number: The link it rode. A doubt about a link that is not the
    ///   one there is now is dropped: it may come late, about a link that was
    ///   replaced meanwhile, and says nothing of the new one. Nor is a second proof
    ///   begun while one is under way.
    func doubt(link number: Int?) {
        guard let number, let holding, holding.number == number, holding.proving == nil else {
            return
        }

        self.holding?.proving = Task { [link = holding.link, limit = services.times.proof] in
            let isProven = await link.proves(within: limit)

            // Taken out meanwhile: whoever did that said what became of it.
            guard self.holding?.number == number else {
                return
            }

            guard isProven else {
                await self.gaveUpUnproven(link, number: number)

                return
            }

            let awaiting = self.holding?.awaitingTheProof ?? []

            self.holding?.proving = nil
            self.holding?.awaitingTheProof = []
            self.holding?.riders.proven()

            for waiting in awaiting {
                waiting.resume(returning: true)
            }

            self.report(.proven)
            self.rest()
        }

        // A link that is being proven is not let go meanwhile: it would read as one
        // that rested, though nothing says that it answers.
        rest()
        report(.doubted)
    }

    /// Has the link that is there proven, whoever asks: the person, or a network
    /// that changed.
    func prove() {
        doubt(link: holding?.number)
    }

    /// When anything arrived last on a link, or `nil` for one that is not the one there now.
    func heard(onLink number: Int?) -> ContinuousClock.Instant? {
        guard let number, let holding, holding.number == number else {
            return nil
        }

        return holding.link.heard
    }

    /// Whether the machine answers on a link, behind what was sent on it: its own reply, and not
    /// what a program prints meanwhile (`SSHLink.answers`). Nothing follows
    /// from it here: whoever asks doubts the link itself when it does not.
    ///
    /// - Parameter number: The link that is meant: `false` for one that is not the one
    ///   there now.
    func answers(onLink number: Int?, silence: Duration, within limit: Duration) async -> Bool {
        guard let number, let holding, holding.number == number else {
            return false
        }

        return await holding.link.answers(silence: silence, within: limit)
    }

    /// Whether a link stands proven, for one who doubted it and waits to hear what
    /// came of that: `true` once the proof under way passed, or at once when none is
    /// and the link is not in doubt.
    ///
    /// `false` once the link is this connection's no more, whatever took it out: a
    /// proof that failed, after which the link said how it ended, its own end, or
    /// the app's leaving, at once, when nothing proves it any more. Nobody waits
    /// for a link that is gone.
    ///
    /// - Parameter number: The link that was doubted. Of a link that is not the one
    ///   there now, nothing is known: `false`.
    func whenProven(link number: Int?) async -> Bool {
        guard let number, let holding, holding.number == number else {
            return false
        }

        guard holding.proving != nil else {
            return !holding.riders.isInDoubt
        }

        return await withCheckedContinuation { waiting in
            // Nobody is left waiting for a link that went in this very moment, or
            // for a proof that is over by now: asked here again, should this ever run
            // a turn after it was asked above.
            guard let holding = self.holding, holding.number == number else {
                waiting.resume(returning: false)

                return
            }

            guard holding.proving != nil else {
                waiting.resume(returning: !holding.riders.isInDoubt)

                return
            }

            self.holding?.awaitingTheProof.append(waiting)
        }
    }

    /// How many wait to hear what the proof under way comes to, which the tests ask.
    var awaitingTheProof: Int {
        holding?.awaitingTheProof.count ?? 0
    }

    /// The link did not prove itself: it is given up, and stays this connection's,
    /// being proven still, until it said how it ended, which `took` then tells: as a
    /// link that did not prove itself when it ended here, by this, and as its own end
    /// when the machine or the network had ended it before. Whoever asks for the
    /// connection meanwhile waits, as for the proof. A link that is given up says
    /// its end within a moment (`SSHLink.abort`).
    private func gaveUpUnproven(_ link: any SSHLink, number: Int) async {
        holding?.isUnproven = true
        link.abort()

        await withCheckedContinuation { waiting in
            // Its end was heard in this very moment, or it was taken out.
            guard self.holding?.number == number else {
                waiting.resume()

                return
            }

            self.holding?.awaitingItsEnd = waiting
        }
    }
}
