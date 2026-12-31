//
//  MobileState+Client.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

// What this app says of itself to the machines' agents (`client`). It says facts and never what
// follows from them: when a phone is told is an agent's to decide, by the rules it was handed.

nonisolated extension MobileState {
    /// Has each connected machine's agent know whether the app is in front, and whether a tab of
    /// that machine is on its screen. Also where this phone wants no notifications, as another one
    /// of the person's may.
    ///
    /// | What happens | What is said |
    /// |---|---|
    /// | A machine is connected | Everything, to it |
    /// | The app is in front, or no more | Everything, to all, at once |
    /// | The person opens or leaves a tab, or a sheet is over it | To its machine |
    /// | The tab on the screen begins to wait, fails or finishes | The same again, to its machine: only so does the agent know that the person saw it, **and that before they leave** |
    /// | 20 seconds in front | Everything, to all |
    /// | The agent does not know the word (64) | Nothing more on this connection |
    ///
    /// So nothing depends on a last word as the app is left, for which there may be no time.
    ///
    /// With a tab goes the mark of the last event the app has of that machine (`heard`): a word can
    /// be under way for a while, and the agent takes for seen only what the app had heard as it
    /// spoke. That another mark came is no reason to speak.
    mutating func followClient() -> [MobileEffect] {
        guard !push.client.isSilent, let zutto else {
            return []
        }

        let tab = watched

        // Under each name of its computer: the agent hears the connection that is newest, whichever
        // name that has.
        let shows = tab.map { Set(names(of: $0.machine, sameAs: sameAs)) } ?? []
        var effects: [MobileEffect] = []

        push.client.said = push.client.said.filter { takesChanges($0.key) }

        for machine in machines.saved.map(\.id) where takesChanges(machine) {
            let session = shows.contains(machine) ? tab?.session : nil
            let news = session.map { self.news(of: $0, on: machine) } ?? []
            var said = push.client.said[machine] ?? PushClient.Said()

            let client = CatalogClient(
                app: zutto,
                kind: CatalogClient.iphone,
                facts: [CatalogClient.front: .flag(push.client.isInFront)],
                visible: session.map { [$0] } ?? []
            )

            if !said.isRefused, said.client != client || !news.isSubset(of: said.news) {
                var word = client

                word.heard.now = session.flatMap { _ in catalog?.machines[machine.catalog]?.mark }
                effects.append(.catalog(.send(machine.catalog, .client(id: CatalogOwnID.client, word))))
            }

            said.client = client
            said.news = news
            push.client.said[machine] = said
        }

        return effects
    }

    /// Takes an agent's answer to what it was told. It changes nothing but that one from before
    /// the word is not told again.
    mutating func takeClientReply(_ reply: CatalogReply, of machine: CatalogMachine) {
        if reply.status == SessionExitStatus.usage, let id = Machine.ID(machine) {
            push.client.said[id]?.isRefused = true
        }
    }

    /// What a session's programs say now that a phone can be told of.
    private func news(of session: String, on machine: Machine.ID) -> Set<PushClient.News> {
        let records = catalog?.machines[machine.catalog]?.statuses[session] ?? []

        return Set(records.filter { PushFile.states.contains($0.state) }.map {
            PushClient.News(record: $0.id, state: $0.state, began: $0.entered?[$0.state])
        })
    }
}
