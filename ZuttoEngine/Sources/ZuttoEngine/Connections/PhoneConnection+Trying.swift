//
//  PhoneConnection+Trying.swift
//  ZuttoEngine
//

internal import ZuttoSSH

// One try: the machine is reached, shows its host key and takes this phone's key, and
// the link that comes of it is kept. Everyone who asks meanwhile waits for it.

extension PhoneConnection {
    /// Begins a try, and says so.
    ///
    /// - Returns: The try, which answers what it came to.
    func attempt(with signer: SSHSigner) -> Task<Attempt, Never> {
        tries += 1

        let number = tries

        let server = SSHServer(
            host: request.host,
            port: request.port,
            user: request.user,
            hostKey: services.hostKey(request.place).flatMap(SSHHostKey.init(line:))
        )

        let task = Task { [ssh = services.ssh, limits = services.limits] () -> Attempt in
            let link: any SSHLink

            do throws(SSHTrouble) {
                link = try await ssh.link(to: server, as: signer, limits: limits)
            } catch {
                return self.failed(number, with: error)
            }

            // Given up meanwhile, as the connection is over or the app's leaving ran
            // out of time: nobody waits for this link, so it is closed again.
            guard self.trying?.number == number else {
                link.close()

                return .givenUp
            }

            self.trying = nil

            guard self.isThere else {
                return await self.closeUnused(link)
            }

            return .link(self.keep(link))
        }

        trying = (number, task)
        report(.trying)

        return task
    }

    /// The try made a link after the app was left: the link is closed again and never
    /// handed out, and its end is waited for, as the leaving waits for this try. The
    /// machine took the login, so nothing is kept of what it refused before.
    private func closeUnused(_ link: any SSHLink) async -> Attempt {
        kept = nil
        report(.unused)
        link.close()

        for await _ in link.events {}

        return .givenUp
    }

    /// Gives up the try under way: what it still comes to reaches nobody, and a link
    /// it makes is closed again.
    func giveUpTheTry() {
        guard let trying else {
            return
        }

        self.trying = nil
        trying.task.cancel()
    }

    /// The try with this number failed. A trouble only the person can mend is kept.
    private func failed(_ number: Int, with trouble: SSHTrouble) -> Attempt {
        guard trying?.number == number else {
            return .givenUp
        }

        trying = nil
        kept = trouble.waitsForThePerson ? trouble : nil
        report(.failed(trouble))

        return .failed(trouble)
    }

    /// Keeps a link that was made: listens to what the network says of it, and lets
    /// it go again when nothing rides it.
    ///
    /// - Returns: The link's number.
    @discardableResult
    func keep(_ link: any SSHLink) -> Int {
        links += 1

        let number = links
        let (ended, ending) = AsyncStream.makeStream(of: Void.self)
        var holding = Holding(number: number, link: link, ended: ended)

        // The events end with the link, and with whoever stops listening.
        holding.listening = Task { [events = link.events] in
            for await event in events {
                self.took(event, ofLink: number)
            }

            ending.finish()
        }

        self.holding = holding
        kept = nil
        report(.opened)
        rest()

        return number
    }

    /// What the network says of the link. When it stops carrying data, and when it
    /// carries again, the link has to prove itself; when it ended, it is gone.
    private func took(_ event: SSHLinkEvent, ofLink number: Int) {
        guard holding?.number == number else {
            return
        }

        switch event {
        case .notUsable, .usable:
            doubt(link: number)

        // One that was given up as it did not prove itself ended here by that. An
        // end of another kind is the link's own, from before it was given up.
        case .ended(let end):
            let isUnproven = holding?.isUnproven == true && end == .closedHere

            _ = takeOut()
            report(isUnproven ? .unproven : .ended(end))
        }
    }
}
