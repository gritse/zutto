//
//  ClaudeImport.swift
//  Hangar
//

/// What the sheet "Import Claude Code Sessions" shows: the Claude Code sessions that run
/// outside Hangar, and which of them the person has ticked.
nonisolated struct ClaudeImport: Equatable, Sendable {
    var phase = ClaudeImportPhase.loading

    /// The sessions to choose from, in the order Claude Code lists them.
    var sessions: [RunningClaudeSession] = []

    /// The ids of the ticked sessions. None is ticked to begin with.
    var ticked: Set<RunningClaudeSession.ID> = []

    /// The ticked sessions, in the order of the list.
    var tickedSessions: [RunningClaudeSession] {
        sessions.filter { ticked.contains($0.id) }
    }

    /// Whether there is anything to import.
    var canImport: Bool {
        !tickedSessions.isEmpty
    }

    /// Whether the list is there and has no session in it.
    var isEmpty: Bool {
        phase == .loaded && sessions.isEmpty
    }
}
