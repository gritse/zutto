//
//  TabReducer.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// Applies an action to the open tab. The rules of where a tab is with its session
/// are the shared library's (`SessionAttachment`): this tells that value what
/// happened and makes what it asks for effects of the tab
/// (`TabState+Telling.swift`). The phone's own are which tab is open, by the surfaces
/// in sight (`TabState+Surfaces.swift`); that each attach has a number, a client and
/// an asker of its own; the picture that stays under a cover; and what is in doubt.
///
/// What a machine, its agent and the app's leaving mean for the tab is told by
/// `mobileReduce`, and so is `show`, after every action: a tab that waits attaches
/// as soon as it can.
///
/// - Parameter facts: What the rest of the state says of a tab.
/// - Returns: The effects; the machine to try again, when the person asked to try a
///   tab whose machine is not connected; and the tab whose session the agent is to be
///   asked to start again, which whoever asks says when it cannot be.
nonisolated func tabReduce(
    tab: inout TabState,
    action: TabAction,
    facts: (WorkspaceTab.ID) -> TabFacts
) -> (effects: [TabEffect], machineToTry: Machine.ID?, sessionToStart: WorkspaceTab.ID?) {
    switch action {
    case .surfaceAppeared(let surface, let id, let isHidden):
        // UIKit says that a surface did appear a second time after a swipe back that
        // was not finished, with no word in between that it went: it counts once.
        if let index = tab.surfaces.firstIndex(where: { $0.id == surface }) {
            guard tab.surfaces[index].tab != id else {
                return ([], nil, nil)
            }

            tab.surfaces.remove(at: index)
        }

        tab.surfaces.append(TabSurface(id: surface, tab: id, isHidden: isHidden))

        return (tab.settle(), nil, nil)

    case .surfaceDisappeared(let surface):
        guard let index = tab.surfaces.firstIndex(where: { $0.id == surface }) else {
            return ([], nil, nil)
        }

        tab.surfaces.remove(at: index)

        return (tab.settle(), nil, nil)

    case .surfaceHid(let surface, let isHidden):
        if let index = tab.surfaces.firstIndex(where: { $0.id == surface }) {
            tab.surfaces[index].isHidden = isHidden
        }

        return ([], nil, nil)

    case .surfaceShows(let surface, let id):
        guard let index = tab.surfaces.firstIndex(where: { $0.id == surface }), tab.surfaces[index].tab != id else {
            return ([], nil, nil)
        }

        tab.surfaces[index].tab = id

        return (tab.settle(), nil, nil)

    case .putAwayDue:
        guard tab.surfaces.isEmpty else {
            return ([], nil, nil)
        }

        return (tab.putAway(), nil, nil)

    case .tryAgain(let id):
        guard tab.open?.id == id else {
            return ([], nil, nil)
        }

        let facts = facts(id)

        return (tab.attachAnew(facts), facts.isConnected ? nil : id.machine, nil)

    case .showHere(let id):
        guard tab.open?.id == id else {
            return ([], nil, nil)
        }

        let facts = facts(id)
        let attachesNow = facts.canAttach && tab.host != nil
        var effects: [TabEffect] = []

        // The person was told before the session was: its refusal is not waited for.
        if TerminalShown(tab.open, facts).cover == .shownElsewhere, tab.open?.attachment.phase != .lost(.replaced) {
            effects += tab.tell(facts) { $0.lost(.replaced, onAnotherMachine: true, tries: TabTimes.tries) }
        }

        effects += tab.tell(facts) { $0.takeBack(attachesNow: attachesNow) }

        return (effects, nil, nil)

    case .startAgain(let id):
        return startAgain(id, in: &tab, facts(id))

    case .doubtDealtWith(let id):
        tab.doubts[id] = nil

        return ([], nil, nil)

    case .painted(let attach):
        guard var open = tab.open, open.attach == attach else {
            return ([], nil, nil)
        }

        open.attachment.attached()
        open.hasPicture = true
        open.isSlow = false
        tab.open = open

        return ([.place(attach: attach, surface: tab.host)], nil, nil)

    case .lost(let attach, let loss, let unconfirmed):
        guard let open = tab.open, open.attach == attach else {
            return ([], nil, nil)
        }

        tab.open?.isSlow = false
        tab.doubts[open.id] = unconfirmed ?? tab.doubts[open.id]

        return (tab.tell(facts(open.id)) { $0.lost(loss, onAnotherMachine: true, tries: TabTimes.tries) }, nil, nil)

    case .shellEnded(let attach):
        guard let open = tab.open, open.attach == attach else {
            return ([], nil, nil)
        }

        // The tab says that its session ended, and attaches no more by itself: what
        // its machine says of the session next decides.
        var effects = tab.tell(facts(open.id)) { $0.lost(.sessionEnded, onAnotherMachine: true, tries: TabTimes.tries) }

        if let attach = tab.open?.attach {
            tab.open?.attach = nil
            effects.append(.letGo(attach: attach))
        }

        return (effects, nil, nil)

    case .endAsked(let attach):
        tab.asked.insert(attach)

        return ([], nil, nil)

    // Whether or not the tab is still open: its surface may have gone meanwhile.
    case .endAnswered(let attach, let id, let input):
        tab.asked.remove(attach)
        tab.doubts[id] = input ?? tab.doubts[id]

        return ([], nil, nil)

    case .attachDue(let id):
        guard tab.open?.id == id else {
            return ([], nil, nil)
        }

        let facts = facts(id)

        // An app that is away attaches nothing: the return does.
        guard facts.isThere else {
            return ([], nil, nil)
        }

        return (tab.tell(facts) { $0.attachDue(machineIsReached: facts.isMachineReached, sessionRuns: facts.sessionRuns) }, nil, nil)

    case .slow(let attach):
        if tab.open?.attach == attach, tab.open?.attachment.phase == .rejoining {
            tab.open?.isSlow = true
        }

        return ([], nil, nil)
    }
}

/// The person's Start Again on a tab that is covered as ended.
///
/// The agent's word and the end of the tab's own connection come in either order, so
/// "ended" covers three things:
///
/// | What the agent says of the session | The tab | What Start Again does |
/// |---|---|---|
/// | Ended, and it can be asked | Any; one that still has an attach lets go of it first | The agent is asked to start it; the tab attaches once it runs |
/// | Ended, and it cannot be asked | Any | Nothing of the tab changes, and the start is handed on all the same: where a change is asked, it is said that this one was not |
/// | Runs | Its shell or its session ended under it | Attaches anew, as Try Again does: the session is there |
/// | Runs | Anything else | Nothing: nothing is ended |
/// | Nothing: the tab is not in its machine's list | Any | Handed on, to be said too |
private nonisolated func startAgain(
    _ id: WorkspaceTab.ID,
    in tab: inout TabState,
    _ facts: TabFacts
) -> (effects: [TabEffect], machineToTry: Machine.ID?, sessionToStart: WorkspaceTab.ID?) {
    let isOpen = tab.open?.id == id

    guard facts.ending != nil else {
        guard facts.isListed else {
            return ([], nil, id)
        }

        guard isOpen, facts.sessionRuns, tab.open?.attachment.phase == .lost(.sessionEnded) else {
            return ([], nil, nil)
        }

        return (tab.attachAnew(facts), nil, nil)
    }

    guard facts.canBeAsked else {
        return ([], nil, id)
    }

    // A tab that is not open is started all the same, and nothing of it changes here.
    guard isOpen else {
        return ([], nil, id)
    }

    // An attach that is still there is the ended session's: kept, the tab would
    // neither wait for the answer nor attach when it comes.
    var effects: [TabEffect] = []

    if tab.open?.attach != nil {
        effects += tab.tell(facts) { $0.putAway() }
    }

    effects += tab.tell(facts) { $0.startAsked() }

    return (effects, nil, id)
}
