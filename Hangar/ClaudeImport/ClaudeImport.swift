//
//  ClaudeImport.swift
//  Hangar
//

/// The import of Claude Code sessions that run outside Hangar, and what its sheet,
/// "Import Claude Code Sessions", shows: the sessions to choose from, and which of them
/// the person has ticked.
nonisolated struct ClaudeImport: Equatable, Sendable {
    var phase = ClaudeImportPhase.loading

    /// The sessions to choose from, in the order Claude Code lists them.
    var sessions: [RunningClaudeSession] = []

    /// The ids of the ticked sessions. None is ticked to begin with.
    var ticked: Set<RunningClaudeSession.ID> = []

    /// Why "Import" cannot be used now, said beside it, or `nil` when it can: with
    /// this Mac's tabs its catalog's, while its agent does not answer.
    var importUnavailable: String?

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
        !tickedSessions.isEmpty && importUnavailable == nil
    }

    /// Whether the list is there and has no session in it.
    var isEmpty: Bool {
        phase == .loaded && sessions.isEmpty
    }
}
