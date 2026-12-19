//
//  ClosingReducer.swift
//  Zutto
//

/// Applies an action to the closing of the window and returns the side effects it calls
/// for. The workspaces reducer hands these actions on to it.
///
/// It closes nothing in the window itself: what the check found idle, or the person
/// said to close anyway, is handed back for the workspaces reducer to close.
///
/// - Parameter tabs: The tabs a request to quit asks about: those whose shells end
///   with the app. A tab that runs in a session is not among them: quitting leaves it
///   running.
/// - Returns: The effects, and what is to be closed now without a further question: a
///   tab, several, or a workspace. Quitting is not handed back: the app quits itself,
///   once the state says it is on its way out.
nonisolated func closingReduce(
    closing: inout ClosingState,
    tabs: [WorkspaceTab.ID],
    panes: Set<WorkspaceTab.ID> = [],
    action: ClosingAction
) -> (effects: [ClosingEffect], toClose: CloseTarget?) {
    var toClose: CloseTarget?

    let effects = reduce(closing: &closing, tabs: tabs, panes: panes, action: action, toClose: &toClose)

    return (effects, toClose)
}

private nonisolated func reduce(
    closing: inout ClosingState,
    tabs: [WorkspaceTab.ID],
    panes: Set<WorkspaceTab.ID>,
    action: ClosingAction,
    toClose: inout CloseTarget?
) -> [ClosingEffect] {
    switch action {
    case .windowCloseRequested:
        // Once the app is quitting, the window closes with it and nothing is left to ask.
        // While a question is open, the request is ignored, as every request to close is.
        guard !closing.isQuitting, closing.confirmation == nil else {
            return []
        }

        return [.quit]

    case .quitRequested(let isSystemShutdown):
        return requestQuit(isSystemShutdown: isSystemShutdown, tabs: tabs, closing: &closing)

    case .runningProcessesChecked(let target, let processNames):
        // An answer that comes while another question is open is dropped with its
        // request. The app is waiting for one all the same, and is told to carry on.
        guard closing.confirmation == nil else {
            return target == .app ? [.answerQuit(false)] : []
        }

        // Ending every session, or starting the old ones again, is asked about
        // whatever runs.
        guard !processNames.isEmpty || target.isAskedWhateverRuns else {
            return close(target, closing: &closing, toClose: &toClose)
        }

        // One pane of a split is asked about as a pane.
        let isAboutAPane = if case .tab(let tab) = target { panes.contains(tab) } else { false }
        let confirmation = CloseConfirmation(target: target, processNames: processNames, isAboutAPane: isAboutAPane)

        closing.confirmation = confirmation

        return [.ask(confirmation)]

    case .confirmed, .confirmedWithLeftovers:
        guard let target = closing.confirmation?.target else {
            return []
        }

        closing.confirmation = nil

        return close(target, closing: &closing, toClose: &toClose)

    case .cancelled:
        let target = closing.confirmation?.target

        closing.confirmation = nil

        // The app is waiting for the answer to its own question, and only for that one.
        return target == .app ? [.answerQuit(false)] : []
    }
}

/// Takes the app's request to quit. The app waits for an answer to every request, and
/// gets it here unless the person is asked first: then the answer follows theirs.
private nonisolated func requestQuit(
    isSystemShutdown: Bool,
    tabs: [WorkspaceTab.ID],
    closing: inout ClosingState
) -> [ClosingEffect] {
    // Logging out, restarting and shutting down are not held up by a question.
    guard !isSystemShutdown else {
        closing.isQuitting = true

        return withdrawQuestion(closing: &closing) + [.answerQuit(true)]
    }

    guard !closing.isQuitting else {
        return [.answerQuit(true)]
    }

    switch closing.confirmation?.target {
    case .app:
        // The person is being asked already. Their answer is the answer to this request too.
        return []

    case .tab, .tabs, .workspace, .everything, .renewal:
        // Another question is open, so the request is ignored, and the app carries on.
        return [.answerQuit(false)]

    case nil:
        return askBeforeClosing(.app, tabs: tabs, closing: closing)
    }
}

/// Takes a request to close the target, or to quit: finds out what still runs in it,
/// so that the person is asked first when something does.
///
/// Every request comes through here, whoever made it, and this is where the rule of
/// one question at a time is kept: while a question is open, a request is ignored.
nonisolated func askBeforeClosing(
    _ target: CloseTarget,
    tabs: [WorkspaceTab.ID],
    unseen: [WorkspaceTab.ID] = [],
    known: [WorkspaceTab.ID: String?] = [:],
    closing: ClosingState
) -> [ClosingEffect] {
    guard closing.confirmation == nil else {
        return []
    }

    return [.checkRunningProcesses(target, tabs: tabs, unseen: unseen, known: known)]
}

/// Drops an open question about closing a tab, tabs or a workspace that is no longer
/// among `workspaces`, and takes it off the screen. What a question is about can go away
/// on its own while the question is open: a shell ends and takes its tab along, and a
/// workspace goes with its last tab.
nonisolated func withdrawQuestion(
    aboutWhatIsGoneFrom workspaces: [Workspace],
    closing: inout ClosingState
) -> [ClosingEffect] {
    let tabs = Set(workspaces.flatMap(\.tabs).map(\.id))
    let isGone: Bool

    switch closing.confirmation?.target {
    case .tab(let tab):
        isGone = !tabs.contains(tab)

    case .tabs(let asked, _):
        // Tabs that went away on their own leave the question about the others open.
        isGone = tabs.isDisjoint(with: asked)

    case .workspace(let id):
        isGone = workspaces[id: id] == nil

    case .app, .everything, .renewal, nil:
        isGone = false
    }

    return isGone ? withdrawQuestion(closing: &closing) : []
}

/// Closes the target without asking: nothing runs in it, or the person said to close
/// it anyway. The app is on its way out from here on, and is told that it quits.
/// Anything else is the window's to close, and is handed back.
private nonisolated func close(
    _ target: CloseTarget,
    closing: inout ClosingState,
    toClose: inout CloseTarget?
) -> [ClosingEffect] {
    switch target {
    case .app:
        closing.isQuitting = true

        return [.answerQuit(true)]

    case .tab, .tabs, .workspace, .everything, .renewal:
        toClose = target

        return []
    }
}

/// Drops the open question, if there is one, and takes it off the screen.
private nonisolated func withdrawQuestion(closing: inout ClosingState) -> [ClosingEffect] {
    guard closing.confirmation != nil else {
        return []
    }

    closing.confirmation = nil

    return [.withdrawQuestion]
}
