//
//  PlayedWorld+Terminal.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol
internal import ZuttoSSH

/// The made-up terminal a world was made for: what it is to be covered with, and how
/// far that got.
nonisolated struct StagedTerminal {
    let tab: WorkspaceTab.ID
    let cover: TerminalCover?
    let hasPicture: Bool
    let isConnectionInDoubt: Bool

    /// The surface that stands in for a real one, while no real one showed the
    /// terminal yet.
    var standIn: Int? = PlayedWorld.standInSurface

    /// Whether a real surface is being painted, behind which what covers the
    /// terminal happens again.
    var awaitsItsPicture = false
}

// A made-up terminal is a terminal of a made-up store with one tab. What covers it
// is the cause's doing: a session another Zutto shows, one that says nothing, a
// machine that went.
//
// Its first picture is told to the store as it is made, as a store's is: the tab is
// opened by something that stands in for a surface, and what its session's first
// answers come to is told as actions. So a preview of a notice alone, with no
// surface, shows the cover at once.
//
// When a real surface shows the terminal, the stand-in goes, and what covers the
// terminal with a last picture under it happens once more behind a real paint: what
// covered it is taken back, the tab attaches, the surface's view is painted, and
// the cause comes again. So the picture under the cover is a real one.

extension PlayedWorld {
    /// The number of the surface that stands in: no real surface has it.
    nonisolated static let standInSurface = -1

    static func terminal(
        showing screen: PreviewScreen,
        cover: TerminalCover?,
        hasPicture: Bool,
        isConnectionInDoubt: Bool,
        doubtfulInput: DoubtfulInput?,
        messageInDoubt: String?
    ) -> TabTerminal {
        var standing = Standing.connected
        var ended: WorkspaceTab.Ending?
        var withPicture = hasPicture

        switch cover {
        // A machine in a trouble of its Zutto there alone ends no attached tab, so a
        // last picture is there only under a trouble of the connection.
        case .reconnecting(let trouble):
            let wanted = trouble.map(Standing.troubled) ?? .connecting(.reaching)
            let cause = PlayedCause(of: wanted, on: .linux)

            withPicture = hasPicture && cause.login != .takes

            if !withPicture {
                standing = wanted
            }

        case .ended(let ending):
            ended = hasPicture ? nil : ending

        case .gone:
            withPicture = false

        case .opening:
            withPicture = false

        default:
            break
        }

        let isClaudeCode = screen == .claudeCode

        let tab = PreviewTab(
            isClaudeCode ? "claude" : "zsh",
            signal: isClaudeCode ? .idle : nil,
            runsClaudeCode: isClaudeCode,
            ended: ended,
            running: isClaudeCode ? .program("claude") : .prompt,
            directory: "/home/kim/work/storefront"
        )

        let store = ZuttoStore.preview([
            PreviewMachine("Workshop", standing: standing, items: [.workspace("Storefront", icon: "cart", tabs: [tab])]),
        ])

        let listed = store.machines.first?.workspaces?.first?.tabs.first?.id
        let machine = store.machines.first?.id ?? Machine.ID(rawValue: "")

        // A tab that is gone is one its machine's list does not have.
        let id = cover == .gone ? WorkspaceTab.ID(machine: machine, session: "gone") : listed ?? WorkspaceTab.ID(machine: machine, session: "")
        let terminal = store.terminal(for: id)

        terminal.kept = store

        guard let world = store.played, cover != .gone else {
            return terminal
        }

        world.staged = StagedTerminal(tab: id, cover: cover, hasPicture: withPicture, isConnectionInDoubt: isConnectionInDoubt)
        world.cause(beforeAttaching: id)

        // Something stands in for a surface, and the tab is open.
        store.tabs.surface(Self.standInSurface, isShownBy: world.standIn)
        store.send(.tab(.surfaceAppeared(Self.standInSurface, id)))

        if withPicture || cover == nil, let attach = store.state.tab.open?.attach {
            store.send(.tab(.painted(attach: attach)))
            world.cause(behindThePictureOf: id, in: store, atOnce: true)
        } else {
            world.tellTheFirstAnswers(of: id, in: store)
        }

        if let doubtfulInput {
            store.send(.tab(.endAnswered(attach: 0, id, inDoubt: doubtfulInput)))
        }

        if let messageInDoubt {
            store.messages.doubted([store.messages.handOver(messageInDoubt, in: id)])
        }

        return terminal
    }

    // MARK: The causes

    /// What a session is lost with so that its terminal says a failure of this kind.
    private static func loss(of failure: TerminalFailure) -> SessionLoss {
        switch failure.kind {
        case .noAnswer: .noAnswer
        case .tooManySessions: .couldNotReach(.sessionsRefused)
        case .olderVersion: .olderVersion
        case .thisAppTooOld: .otherVersion
        case .notStarted: .unreachable
        default: .protocolError
        }
    }

    /// What is so before the tab ever attaches, for a cover with no picture under
    /// it: its session is another Zutto's, says nothing, or fails.
    private func cause(beforeAttaching tab: WorkspaceTab.ID) {
        guard let staged, !staged.hasPicture else {
            return
        }

        switch staged.cover {
        case .shownElsewhere:
            tabs.shownElsewhere.insert(tab)

        case .opening:
            tabs.silent.insert(tab)

        case .failed(let failure):
            tabs.losses[tab] = Self.loss(of: failure)

        default:
            break
        }
    }

    /// Tells the store what the first answers of a session that was never painted
    /// come to: one that is slow, one another Zutto shows, one that fails, however
    /// often the tab tries.
    private func tellTheFirstAnswers(of tab: WorkspaceTab.ID, in store: ZuttoStore) {
        guard let staged else {
            return
        }

        switch staged.cover {
        case .opening(isSlow: true):
            if let attach = store.state.tab.open?.attach {
                store.send(.tab(.slow(attach: attach)))
            }

        case .shownElsewhere:
            tellLosses(of: tab, with: .replaced, until: staged.cover, in: store)

        case .failed(let failure):
            tellLosses(of: tab, with: Self.loss(of: failure), until: staged.cover, in: store)

        default:
            break
        }
    }

    /// Tells the store that the tab's attach was lost, and each one it makes again,
    /// until its terminal is covered as it is to be.
    private func tellLosses(of tab: WorkspaceTab.ID, with loss: SessionLoss, until cover: TerminalCover?, in store: ZuttoStore) {
        for _ in 0..<64 where store.terminal(for: tab).cover != cover {
            if let attach = store.state.tab.open?.attach {
                store.send(.tab(.lost(attach: attach, loss, unconfirmed: nil)))
            } else {
                store.send(.tab(.attachDue(tab)))
            }
        }
    }

    /// What covers the terminal happens, behind a picture that is there.
    ///
    /// - Parameter atOnce: Whether the store is told what it comes to in the same
    ///   turn, as for a first picture; otherwise the store finds out by itself.
    private func cause(behindThePictureOf tab: WorkspaceTab.ID, in store: ZuttoStore, atOnce: Bool) {
        guard let staged, let machine = machine(tab.machine) else {
            return
        }

        if staged.isConnectionInDoubt, let connection = store.connections.connection(of: machine.id) {
            ssh.link(to: machine.host)?.proveAlways(nil)
            connection.doubt(link: connection.holding?.number)
        }

        switch staged.cover {
        case nil, .gone, .opening:
            break

        case .shownElsewhere:
            showElsewhere(tab)

            if atOnce {
                tellLosses(of: tab, with: .replaced, until: staged.cover, in: store)
            }

        case .failed(let failure):
            let loss = Self.loss(of: failure)

            tabs.losses[tab] = loss
            tabs.client(of: tab)?.lose(loss)

            if atOnce {
                tellLosses(of: tab, with: loss, until: staged.cover, in: store)
            }

        case .ended(let ending):
            let reason: CatalogEndReason = switch ending {
            case .lost: .lost
            case .asked: .asked
            case .renewing: .renewing
            default: .exited
            }

            guard atOnce else {
                machine.agent.end(session: tab.session, because: reason)

                return
            }

            // The agent tells it to whoever follows it, which nobody does yet.
            if let event = machine.agent.catalog.end(session: tab.session, because: reason) {
                machine.agent.statuses[tab.session] = nil
                store.send(.catalog(.told(machine.id.catalog, event)))
            }

        // On its way, with a picture: the app was left and is back, and the machine
        // has not answered yet. That is what happens here, for real.
        case .reconnecting(nil):
            machine.cause = PlayedCause(of: .connecting(.reaching), on: machine.system)
            keep(machine, answering: 0)
            store.enteredBackground()
            store.becameActive()

        case .reconnecting(let trouble?):
            let standing = Standing.troubled(trouble)

            guard atOnce else {
                set(standing, of: machine.id)

                return
            }

            goNow(machine, to: standing, in: store)
            tabs.client(of: tab)?.lose(.connectionLost)

            if let attach = store.state.tab.open?.attach {
                store.send(.tab(.lost(attach: attach, .connectionLost, unconfirmed: nil)))
            }
        }
    }

    /// A machine that was connected goes, and the store is told in the same turn
    /// what that comes to: its link ended, its agent's connection with it, and the
    /// next try met the machine as it is now.
    private func goNow(_ machine: PlayedMachine, to standing: Standing, in store: ZuttoStore) {
        guard let connection = store.connections.connection(of: machine.id) else {
            return
        }

        let link = connection.takeOut()?.link

        connection.report(.ended(.machineClosed))
        (link as? FakeSSHLink)?.tell(.ended(.machineClosed))
        store.send(.catalog(.unreachable(machine.id.catalog, .connectionEnded)))

        machine.cause = PlayedCause(of: standing, on: machine.system)
        machine.agent.answers = 0
        keep(machine, answering: 0)

        if case .fails(let trouble) = machine.cause.login {
            connection.kept = trouble.waitsForThePerson ? trouble : nil
            connection.report(.failed(trouble))
            store.send(.catalog(.unreachable(machine.id.catalog, PlayedCause.said(of: trouble))))
        }
    }

    /// Whether a terminal is covered with the kind of thing it is to be covered
    /// with: which trouble or failure the engine says may come a moment later.
    private nonisolated static func isCovered(_ cover: TerminalCover?, as wanted: TerminalCover?) -> Bool {
        switch (cover, wanted) {
        case (.reconnecting, .reconnecting), (.failed, .failed), (.ended, .ended): true
        default: cover == wanted
        }
    }

    // MARK: A real surface

    /// A surface shows a tab's terminal. For the made-up terminal's first real
    /// surface the stand-in goes, and what covered the terminal over a picture is
    /// taken back, so that the tab attaches and the surface's own view is painted.
    func stage(_ tab: WorkspaceTab.ID, on surface: Int) {
        guard var staged, staged.tab == tab, let standIn = staged.standIn, surface != standIn, let store else {
            return
        }

        staged.standIn = nil
        staged.awaitsItsPicture = staged.hasPicture || staged.cover == nil
        self.staged = staged

        store.tabs.surfaceWent(standIn)
        store.send(.tab(.surfaceDisappeared(standIn)))

        guard staged.awaitsItsPicture, let machine = machine(tab.machine) else {
            return
        }

        // Meanwhile the terminal goes on saying what it said: a preview of a cover
        // does not blink as it is first shown.
        store.showing.heldTerminal = tab

        if staged.isConnectionInDoubt, let link = ssh.link(to: machine.host) {
            link.proveAlways(true)

            if link.proving > 0 {
                link.prove(true)
            }
        }

        switch staged.cover {
        // The tab's attach was made for the stand-in, which reads no session: its
        // connection ends, the stand-in's shell says so, and the tab attaches anew.
        case nil, .gone, .opening:
            tabs.client(of: tab)?.lose(.connectionLost)

            if let attach = store.state.tab.open?.attach {
                self.standIn.shell(ofAttach: attach)?.onLost()
            }

        case .shownElsewhere:
            store.send(.tab(.showHere(tab)))

        case .failed:
            tabs.losses[tab] = nil
            store.send(.tab(.tryAgain(tab)))

        case .ended:
            machine.agent.change(.restart(id: 0, session: tab.session))

        case .reconnecting:
            set(.connected, of: machine.id)
        }
    }

    /// An attach was painted: when it is the made-up terminal's, in its first real
    /// surface, what covers the terminal happens again, behind the picture.
    func painted(_ attach: Int) {
        guard var staged, staged.awaitsItsPicture, let store, store.state.tab.open?.id == staged.tab, store.state.tab.open?.attach == attach else {
            return
        }

        staged.awaitsItsPicture = false
        self.staged = staged

        // Behind this action, which says that the picture is there; and once the
        // store found out what came of it, the terminal says what the state says again.
        Task { [weak self] in
            self?.cause(behindThePictureOf: staged.tab, in: store, atOnce: false)

            // Two seconds at most: whatever the state says then is said.
            for _ in 0..<200 where !Self.isCovered(TerminalShown(of: staged.tab, in: store.state).cover, as: staged.cover) {
                try? await Task.sleep(for: .milliseconds(10))
            }

            store.showing.heldTerminal = nil
            store.send(.holdLists(store.state.holdsLists))
        }
    }
}
