//
//  MobileState+Client.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol
internal import ZuttoPush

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
    /// | The person looked at a tab for a second (`lookedAt`), or leaves it, or a sheet is over it | To its machine |
    /// | The tab on the screen begins to wait, fails or finishes | The same again, to its machine: only so does the agent know that the person saw it, **and that before they leave** |
    /// | Something begins in another tab that this phone's rules have an iPhone in use drop | The same: only what the app had heard of is dropped, so a word that comes late would have the person told of it once they leave |
    /// | 20 seconds in front | Everything, to all |
    /// | The agent does not know the word (64) | Nothing more on this connection |
    ///
    /// So nothing depends on a last word as the app is left, for which there may be no time.
    ///
    /// With every word goes the mark of the last event the app has of that machine (`heard`): a word
    /// can be under way for a while, and the agent takes for seen, or drops, only what the app had
    /// heard as it spoke. That another mark came is no reason to speak: each event of every tab
    /// would be one, for nothing by the usual rules.
    ///
    /// The person sees the tab as the connection of its own name has it. When another name of the
    /// computer brings news of it first, the picture may stand still, so that name says neither the
    /// mark nor that anything is new until the tab's own has the same.
    mutating func followClient() -> [MobileEffect] {
        guard !push.client.isSilent, let zutto else {
            return []
        }

        let tab = lookedAt

        // Under each name of its computer: the agent hears the connection that is newest, whichever
        // name that has.
        let shows = tab.map { Set(names(of: $0.machine, sameAs: sameAs)) } ?? []
        let dropped = push.client.isInFront ? droppedStates : [String]()
        var effects: [MobileEffect] = []

        push.client.said = push.client.said.filter { takesChanges($0.key) }

        for machine in machines.saved.map(\.id) where takesChanges(machine) {
            let session = shows.contains(machine) ? tab?.session : nil
            var said = push.client.said[machine] ?? PushClient.Said()
            var news = self.news(on: machine, of: session, dropped: dropped)
            let isAhead = tab.map { isAhead(machine, of: $0, showing: session) } ?? false

            if isAhead {
                news.formIntersection(said.news)
            }

            let client = CatalogClient(
                app: zutto,
                kind: CatalogClient.iphone,
                facts: [CatalogClient.front: .flag(push.client.isInFront)],
                visible: session.map { [$0] } ?? []
            )

            if !said.isRefused, said.client != client || !news.isSubset(of: said.news) {
                var word = client

                word.heard.now = isAhead ? nil : catalog?.machines[machine.catalog]?.mark
                effects.append(.catalog(.send(machine.catalog, .client(id: CatalogOwnID.client, word))))
            }

            said.client = client
            said.news = news
            push.client.said[machine] = said
        }

        return effects
    }

    /// Takes an agent's answer to what it was told. It changes nothing but that one from before
    /// the word is not told again, and that it took no rules, which came with the word: it skipped
    /// them as it took the phone.
    mutating func takeClientReply(_ reply: CatalogReply, of machine: CatalogMachine) {
        guard reply.status == SessionExitStatus.usage, let id = Machine.ID(machine) else {
            return
        }

        push.client.said[id]?.isRefused = true

        if let phone = push.shared.machines.first(where: { $0.machine == id.rawValue })?.phone {
            push.told[phone.uuidString]?.rules = nil
        }
    }

    /// Whether another name of the open tab's computer knows something of the tab that the tab's own
    /// connection has not brought.
    private func isAhead(_ machine: Machine.ID, of tab: WorkspaceTab.ID, showing session: String?) -> Bool {
        guard let session, machine != tab.machine else {
            return false
        }

        return !news(on: machine, of: session, dropped: []).isSubset(of: news(on: tab.machine, of: session, dropped: []))
    }

    /// The states a phone is never told of while an iPhone is in use, by the rules of this one.
    private var droppedStates: [String] {
        PushFile.states.filter {
            push.usedRules.states?[$0]?.whileActive?[CatalogClient.iphone] == CatalogPushRules.Act.drop.rawValue
        }
    }

    /// What a machine's programs say now that its agent has to know this app had heard of: what a
    /// phone can be told of in the tab on the screen, and what is dropped in any.
    private func news(on machine: Machine.ID, of session: String?, dropped: [String]) -> Set<PushClient.News> {
        guard session != nil || !dropped.isEmpty, let statuses = catalog?.machines[machine.catalog]?.statuses else {
            return []
        }

        var news: Set<PushClient.News> = []

        for (its, records) in statuses {
            let states = its == session ? PushFile.states : dropped

            for record in records where states.contains(record.state) {
                news.insert(PushClient.News(session: its, record: record.id, state: record.state, began: record.entered?[record.state]))
            }
        }

        return news
    }
}
