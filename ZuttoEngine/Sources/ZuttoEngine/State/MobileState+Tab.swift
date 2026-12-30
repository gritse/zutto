//
//  MobileState+Tab.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol

// What the rest of the state means for the open tab, which `mobileReduce` tells the
// tab's part: what its machine's catalog and connection say of it, what an agent's
// word means for it, and the outcome of its program that the person saw.

nonisolated extension MobileState {
    /// What the rules of an open tab need of a tab's machine, its catalog and its
    /// connection.
    func facts(of id: WorkspaceTab.ID) -> TabFacts {
        var facts = TabFacts()

        facts.isThere = isThere
        facts.zutto = zutto ?? ""

        guard let record = machines.record(id.machine) else {
            return facts
        }

        let connection = connections.records[id.machine]
        let known = catalog?.machines[id.machine.catalog]

        facts.isMachineListed = true
        facts.system = record.system
        facts.isLinkSure = connection?.phase == .open

        switch Standing(connection: connection, catalog: known) {
        case .connected: facts.isConnected = true
        case .troubled(let trouble): facts.trouble = trouble
        case .connecting, .updating: break
        }

        guard let known, let view = known.view else {
            return facts
        }

        facts.isListKnown = id != push.taps.expected
        facts.isMachineReached = known.isMachineReached
        facts.canBeAsked = takesChanges(id.machine)

        guard let session = view.session(id.session), session.workspace != nil else {
            return facts
        }

        facts.isListed = true
        facts.sessionRuns = known.canAttach(to: session.id)
        facts.socket = session.socket.isEmpty ? nil : session.socket
        facts.isShownElsewhere = known.isShown(session.id, byAnotherThan: facts.zutto)

        if session.state == .ended, !known.isStarting(session.id) {
            facts.ending = WorkspaceTab.Ending(session.endReason)
        }

        return facts
    }

    /// Whether a tab is gone for good, and with it what is kept of it: its machine is, or the
    /// Zutto that had the tab says so itself.
    ///
    /// Not while the list of machines cannot be read, when none is listed. Not by a list that
    /// may be behind, nor by what the person asked and is not answered: a tab they close is out
    /// of sight at once, and is back when the machine refuses, or never hears of it. And not by
    /// another catalog's list: at the machine's new address may be another computer.
    ///
    /// - Parameter catalog: The id of the catalog the tab was in; `nil` when nobody knows.
    func isKnownToBeGone(_ tab: WorkspaceTab.ID, from catalog: String?) -> Bool {
        guard machines.unreadable.isEmpty else {
            return false
        }

        guard machines.record(tab.machine) != nil else {
            return true
        }

        guard let known = self.catalog?.machines[tab.machine.catalog], known.isCatalogKnown,
              let told = known.mirror, told.id == catalog else {
            return false
        }

        return facts(of: tab).isGone && told.session(tab.id.inCatalog)?.workspace == nil
    }

    /// The id of the catalog a tab is listed in, as its machine told it last, in this run or
    /// before; `nil` while no list has it, and for an agent that says no id.
    func catalogListing(_ tab: WorkspaceTab.ID) -> String? {
        guard let list = catalog?.machines[tab.machine.catalog]?.view ?? savedLists[tab.machine]?.catalog,
              list.session(tab.id.inCatalog) != nil, !list.id.isEmpty else {
            return nil
        }

        return list.id
    }

    /// What the outcomes the person saw of a machine's programs are kept under: its
    /// catalog's id, so that a machine listed under two names has them once, and the
    /// machine's own id while its agent said no catalog or none with an id.
    func seenKey(of machine: Machine.ID) -> String {
        guard let catalog = catalog?.machines[machine.catalog]?.view?.id, !catalog.isEmpty else {
            return "machine " + machine.rawValue
        }

        return catalog
    }

    /// Whether Claude Code is gone from a tab though its status is still there, as one that was killed leaves it: the
    /// machine saw it in front of the tab, and now sees the tab's shell.
    ///
    /// That the shell is in front says nothing by itself: a shell without job control runs a program in its own
    /// place there, as one started from the end of `.bashrc`, after `set +m` or by a script, and Claude Code lives
    /// for as long as that is said. So only what was seen in front before counts as gone (`fronted`).
    func isClaudeCodeGone(from tab: WorkspaceTab.ID) -> Bool {
        guard fronted[tab.machine]?.contains(tab.id.inCatalog) == true,
              let facts = catalog?.machines[tab.machine.catalog]?.facts[tab.id.inCatalog], facts.atPrompt == true,
              let program = facts.executable else {
            return false
        }

        // `exec claude` has the terminal as the shell had it.
        return Self.shells.contains((program as NSString).lastPathComponent)
    }

    /// The names of the shells that give a program a place of its own in front, `busybox` being the one of small
    /// Linux systems.
    private static let shells: Set = ["ash", "bash", "busybox", "csh", "dash", "fish", "ksh", "mksh", "nu", "sh", "tcsh", "xonsh", "zsh"]

    /// Notes in which of a machine's sessions Claude Code was seen in front, now that its agent told something, and
    /// forgets those whose program no longer says that it is Claude Code.
    mutating func noteWhatIsInFront(on machine: CatalogMachine) {
        guard let id = Machine.ID(machine), let known = catalog?.machines[machine] else {
            return
        }

        let sessions = known.statuses.filter { ProgramStatus(ListShown.bounded($0.value))?.reportsAsClaudeCode == true }.map(\.key)
        let before = fronted[id] ?? []
        let now = Set(sessions.filter { before.contains($0) || known.facts[$0]?.atPrompt == false })

        if now != before {
            fronted[id] = now.isEmpty ? nil : now
        }
    }

    /// The attach that takes what is typed now, or `nil` while none does.
    var inputTaker: Int? {
        guard let open = tab.open, open.takesInput(facts(of: open.id)) else {
            return nil
        }

        return open.attach
    }

    /// What holds for the open tab after every action: one that went from its
    /// machine's list lets go of its session, one that waits and can attach
    /// attaches, and an outcome of its program that is on screen is seen. And what
    /// is in doubt of a tab that is gone is forgotten.
    mutating func followOpenTab() -> [MobileEffect] {
        for doubted in tab.doubts.keys where facts(of: doubted).isGone {
            tab.doubts[doubted] = nil
        }

        guard let id = tab.open?.id else {
            return []
        }

        let facts = facts(of: id)
        let effects = tab.letGoOfWhatWent(facts) + tab.show(facts)

        seeOutcome(of: id)

        return effects.map(MobileEffect.tab)
    }

    /// Tells the open tab what a word of its machine's agent means for it, in the
    /// order the shared rules ask for (`SessionAttachment`).
    ///
    /// - Parameters:
    ///   - changes: What the shared library's reducer handed back.
    ///   - machine: The machine the action was about.
    ///   - before: What the machine's catalog showed before the action.
    mutating func tellOpenTab(_ changes: CatalogChanges, of machine: CatalogMachine, since before: Catalog?) -> [MobileEffect] {
        guard let id = tab.open?.id, id.machine.catalog == machine, let known = catalog?.machines[machine] else {
            return []
        }

        let facts = facts(of: id)
        let session = id.session
        var effects: [TabEffect] = []

        // The session runs again, in a holder of its own. A tab that lost it waits to
        // be shown. One that still has the ended session's connection, as the agent's
        // word overtook that connection's end, lets go of it and attaches anew: it
        // would end under "ended" over a session that runs.
        if known.restartedSessions(since: before).contains(session) {
            if tab.open?.hasAnEndedSessionsAttach == true {
                effects += tab.tell(facts) { $0.putAway() }
            } else {
                effects += tab.tell(facts) { $0.restarted() }
            }
        }

        if known.view?.session(session)?.state == .ended, let attach = tab.open?.attach {
            tab.open?.endedUnder = attach
        }

        if changes.refused.contains(session) {
            effects += tab.tell(facts) { attachment in
                attachment.startRefused()

                return []
            }
        }

        // No window shows it any more, or it ended: nobody else has it.
        if changes.unshown.contains(session) || known.view?.session(session)?.state == .ended {
            effects += tab.tell(facts) { $0.unshown() }
        }

        if changes.shownElsewhere.contains(session) {
            effects += tab.tell(facts) { $0.shownElsewhere() }
        }

        if changes.started.contains(session) {
            effects += tab.tell(facts) { $0.started() }
        }

        if changes.notReached == machine {
            effects += tab.tell(facts) { $0.machineWentAway() }
        }

        if changes.reached == machine {
            effects += tab.tell(facts) { $0.machineIsBack(sessionRuns: facts.sessionRuns) }
        }

        return effects.map(MobileEffect.tab)
    }

    /// Asks a tab's machine to start its ended session again, the way every change
    /// is asked (`MobileState+Asking.swift`): a start the agent refuses, or that
    /// was never sent, is a failed change. Nothing is asked for a session that runs
    /// or is being started, which is no failure.
    mutating func askToStart(_ id: WorkspaceTab.ID) -> [MobileEffect] {
        guard let shown = list(of: id.machine)?.tabs[id] else {
            return fail(.startAgain, about: nil, on: id.machine, whyMissing(on: id.machine))
        }

        return change(.startAgain, about: shown.label, on: id.machine) { known in
            [known.askToRestart(id.session)].compactMap { $0 }
        }
    }

    /// The outcome of the open tab's program is seen while its terminal is shown:
    /// in sight, with nothing over it.
    private mutating func seeOutcome(of id: WorkspaceTab.ID) {
        guard tab.host != nil, let open = tab.open, TerminalShown(open, facts(of: id)).cover == nil else {
            return
        }

        guard let records = catalog?.machines[id.machine.catalog]?.statuses[id.session], let outcome = SeenOutcome(records) else {
            return
        }

        let key = seenKey(of: id.machine)

        if seen[key]?[id.session] != outcome {
            seen[key, default: [:]][id.session] = outcome
        }
    }

    /// Forgets the outcomes that were seen of a machine's sessions whose programs
    /// say something else now, or the same anew, and of sessions that went: what
    /// they finish at next is news again.
    mutating func forgetOutcomes(of machine: CatalogMachine) {
        guard let id = Machine.ID(machine), let known = catalog?.machines[machine], let view = known.view else {
            return
        }

        let key = seenKey(of: id)

        guard let was = seen[key] else {
            return
        }

        let still = was.filter { session, outcome in
            view.session(session) != nil && known.statuses[session].flatMap(SeenOutcome.init) == outcome
        }

        if still != was {
            seen[key] = still.isEmpty ? nil : still
        }
    }
}
