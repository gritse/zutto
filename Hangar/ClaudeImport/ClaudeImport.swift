//
//  ClaudeImport.swift
//  Hangar
//

/// The import of Claude Code sessions that run outside Hangar, and what its sheet,
/// "Import Claude Code Sessions", shows: the sessions to choose from, and which of them
/// the person has ticked.
nonisolated struct ClaudeImport: Identifiable, Equatable, Sendable {
    /// There is one import at a time, so to its sheet every import is the same one: the
    /// sheet stays open while the list comes in and the ticks change.
    var id: Int { 0 }

    var phase = ClaudeImportPhase.loading

    /// The sessions to choose from, in the order Claude Code lists them.
    var sessions: [RunningClaudeSession] = []

    /// The ids of the ticked sessions. None is ticked to begin with.
    var ticked: Set<RunningClaudeSession.ID> = []

    /// The ticked sessions, in the order of the list.
    var tickedSessions: [RunningClaudeSession] {
        sessions.filter { ticked.contains($0.id) }
    }

    /// Whether the import has a sheet. It has none only while the first launch still
    /// asks whether there is a session to offer.
    var hasSheet: Bool {
        phase != .probing
    }

    /// Whether Claude Code is being asked right now, with or without a sheet.
    var isAsking: Bool {
        phase == .probing || phase == .loading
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
