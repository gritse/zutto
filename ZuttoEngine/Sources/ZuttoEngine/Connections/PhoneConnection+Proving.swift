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

            self.holding?.proving = nil

            if isProven {
                self.holding?.riders.proven()
                self.report(.proven)
                self.rest()
            } else {
                self.takeOut()?.link.abort()
                self.report(.unproven)
            }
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
}
