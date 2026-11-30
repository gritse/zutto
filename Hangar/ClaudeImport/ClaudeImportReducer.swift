//
//  ClaudeImportReducer.swift
//  Hangar
//

/// Applies an action to the import of Claude Code sessions and returns the side effects
/// it calls for. The workspaces reducer hands these actions on to it.
///
/// The sessions that are imported keep running where they are: Hangar ends nothing. Each
/// gets a workspace whose one tab enters the command that resumes it.
nonisolated func claudeImportReduce(state: inout WorkspacesState, action: ClaudeImportAction) -> [WorkspacesEffect] {
    switch action {
    case .requested:
        guard state.claudeImport == nil else {
            return []
        }

        state.claudeImport = ClaudeImport()

        return [.claudeImport(.list)]

    case .listed(let sessions, let ownProcesses):
        guard state.claudeImport?.phase == .loading else {
            return []
        }

        let sessions = sessionsOutsideHangar(sessions, ownProcesses: ownProcesses, in: state)

        state.claudeImport?.sessions = sessions
        state.claudeImport?.phase = .loaded

        return []

    case .listFailed(let message):
        guard state.claudeImport?.phase == .loading else {
            return []
        }

        state.claudeImport?.phase = .failed(message: message)

        return []

    case .firstLaunchListed(let sessions, let ownProcesses):
        let sessions = sessionsOutsideHangar(sessions, ownProcesses: ownProcesses, in: state)

        guard state.claudeImport == nil, !sessions.isEmpty else {
            return []
        }

        state.claudeImport = ClaudeImport(phase: .loaded, sessions: sessions)

        return []

    case .setTicked(let id, let isTicked):
        guard state.claudeImport?.sessions.contains(where: { $0.id == id }) == true else {
            return []
        }

        if isTicked {
            state.claudeImport?.ticked.insert(id)
        } else {
            state.claudeImport?.ticked.remove(id)
        }

        return []

    case .confirmed:
        guard let sheet = state.claudeImport else {
            return []
        }

        state.claudeImport = nil

        return addWorkspaces(resuming: sheet.tickedSessions, in: &state)

    case .cancelled:
        state.claudeImport = nil

        return []
    }
}

/// The sessions that are not in Hangar already: neither run by a process in one of its
/// tabs, nor the session a tab is known to have.
private nonisolated func sessionsOutsideHangar(
    _ sessions: [RunningClaudeSession],
    ownProcesses: Set<Int32>,
    in state: WorkspacesState
) -> [RunningClaudeSession] {
    let ownSessions = Set(state.allTabs.compactMap(\.claudeSession?.id))

    return sessions.filter { !ownProcesses.contains($0.pid) && !ownSessions.contains($0.id) }
}

/// Adds one workspace for each session, after the existing ones, and selects the first.
/// Each has one tab, which starts in the session's folder and enters the command that
/// resumes the session, or starts Claude Code anew when the session holds no
/// conversation yet. A session whose id is not one Claude Code would give is skipped.
private nonisolated func addWorkspaces(
    resuming sessions: [RunningClaudeSession],
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    var effects: [WorkspacesEffect] = []
    var first: Workspace.ID?

    for session in sessions {
        guard let command = ClaudeSession(id: session.id).command(resuming: session.hasConversation) else {
            continue
        }

        state.createdCount += 1

        let id = state.createdCount
        let tab = WorkspaceTab(id: WorkspaceTab.ID(workspace: id, number: 1), directory: session.folder)

        state.workspaces.append(
            Workspace(id: id, number: state.freeWorkspaceNumber, tabs: [tab], selectedTab: tab.id, createdTabCount: 1)
        )

        first = first ?? id
        effects += [.tabs(.startSession(tab.id)), .tabs(.enterCommand(tab.id, command))]
    }

    if let first {
        state.selection = first
    }

    return effects
}
