//
//  ClaudeImportReducer.swift
//  Hangar
//

/// Applies an action to the import of Claude Code sessions and returns the side effects
/// it calls for. The workspaces reducer hands these actions on to it. Without an import
/// under way, there is none: `nil`.
///
/// What "Import" does to the window is the window's: the import hands over the ticked
/// sessions as its sheet closes, and the workspaces reducer gives each a workspace.
///
/// - Parameter ownTabs: The window's tabs, which the reducer reads and never changes.
///   A session one of them is known to have is left out of the list, and Claude Code is
///   asked together with what runs in them.
/// - Returns: The effects, and with "Import" the sessions to bring over, in the order
///   of the list. For every other action there are none.
nonisolated func claudeImportReduce(
    claudeImport: inout ClaudeImport?,
    ownTabs: [WorkspaceTab],
    action: ClaudeImportAction
) -> (effects: [ClaudeImportEffect], imported: [RunningClaudeSession]) {
    // The ticks go away with the sheet, so the sessions are taken before it closes.
    let imported = action == .confirmed ? claudeImport?.tickedSessions ?? [] : []

    return (reduce(claudeImport: &claudeImport, ownTabs: ownTabs, action: action), imported)
}

private nonisolated func reduce(
    claudeImport: inout ClaudeImport?,
    ownTabs: [WorkspaceTab],
    action: ClaudeImportAction
) -> [ClaudeImportEffect] {
    switch action {
    case .requested:
        guard claudeImport?.hasSheet != true else {
            return []
        }

        claudeImport = ClaudeImport()

        return [.list(ownTabs: ownTabs.map(\.id))]

    case .firstLaunch:
        guard claudeImport == nil else {
            return []
        }

        claudeImport = ClaudeImport(phase: .probing)

        return [.list(ownTabs: ownTabs.map(\.id))]

    case .listed(let sessions, let ownProcesses):
        let sessionsInHangar = Set(ownTabs.compactMap(\.claudeSession?.id))
        var listed = Set<String>()

        // One session runs twice once it is resumed elsewhere: it is offered once.
        let sessions = sessions.filter {
            !ownProcesses.contains($0.pid) && !sessionsInHangar.contains($0.id) && listed.insert($0.id.lowercased()).inserted
        }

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

    // The window's, not the import's.
    case .offerExpired:
        return []

    case .confirmed, .cancelled:
        let wasAsking = claudeImport?.isAsking == true

        claudeImport = nil

        // Nobody waits for the answer of an import that is over.
        return wasAsking ? [.cancelListing] : []
    }
}
