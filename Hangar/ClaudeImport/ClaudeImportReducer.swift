//
//  ClaudeImportReducer.swift
//  Hangar
//

/// Applies an action to the import of Claude Code sessions and returns the side effects
/// it calls for. The workspaces reducer hands these actions on to it. Without an import
/// under way, there is none: `nil`.
///
/// What "Import" does to the window is the window's: the workspaces reducer gives each
/// ticked session a workspace.
///
/// - Parameter sessionsInHangar: The ids of the sessions Hangar's own tabs are known to
///   have, which the reducer reads and never changes. They are left out of the list.
nonisolated func claudeImportReduce(
    claudeImport: inout ClaudeImport?,
    sessionsInHangar: Set<RunningClaudeSession.ID>,
    action: ClaudeImportAction
) -> [ClaudeImportEffect] {
    switch action {
    case .requested:
        guard claudeImport?.hasSheet != true else {
            return []
        }

        claudeImport = ClaudeImport()

        return [.list]

    case .firstLaunch:
        guard claudeImport == nil else {
            return []
        }

        claudeImport = ClaudeImport(phase: .probing)

        return [.list]

    case .listed(let sessions, let ownProcesses):
        let sessions = sessions.filter { !ownProcesses.contains($0.pid) && !sessionsInHangar.contains($0.id) }

        switch claudeImport?.phase {
        case .loading:
            claudeImport?.sessions = sessions
            claudeImport?.phase = .loaded

        case .probing:
            // Nobody asked for the list: with no session to offer, no sheet opens.
            claudeImport = sessions.isEmpty ? nil : ClaudeImport(phase: .loaded, sessions: sessions)

        case .loaded, .failed, nil:
            break
        }

        return []

    case .listFailed(let message):
        switch claudeImport?.phase {
        case .loading:
            claudeImport?.phase = .failed(message: message)

        case .probing:
            // Nobody asked for the list, so nobody is told that it could not be had.
            claudeImport = nil

        case .loaded, .failed, nil:
            break
        }

        return []

    case .setTicked(let id, let isTicked):
        guard claudeImport?.sessions.contains(where: { $0.id == id }) == true else {
            return []
        }

        if isTicked {
            claudeImport?.ticked.insert(id)
        } else {
            claudeImport?.ticked.remove(id)
        }

        return []

    case .confirmed, .cancelled:
        let wasAsking = claudeImport?.isAsking == true

        claudeImport = nil

        // Nobody waits for the answer of an import that is over.
        return wasAsking ? [.cancelListing] : []
    }
}
