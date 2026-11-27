//
//  ClaudeSession+Saved.swift
//  Hangar
//

// Both directions between a Claude Code session in the state and the one kept between
// launches.

nonisolated extension ClaudeSession {
    /// The session as it is kept between launches.
    var saved: SavedClaudeSession {
        SavedClaudeSession(id: id, configFolder: configFolder)
    }

    /// A saved session as it goes back into the state.
    init(saved: SavedClaudeSession) {
        self.init(id: saved.id, configFolder: saved.configFolder)
    }
}
