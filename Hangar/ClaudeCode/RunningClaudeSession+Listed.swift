//
//  RunningClaudeSession+Listed.swift
//  Hangar
//

import Foundation
import HangarRelay

nonisolated extension RunningClaudeSession {
    /// A session as `claude agents --json` lists it, read by the package
    /// (`ClaudeCodeProgram.running`), here or by this Mac's agent for the import.
    /// Whether it holds a conversation is the agent's to say, and is taken to
    /// otherwise.
    init(listed: CatalogClaudeSession) {
        self.init(
            id: listed.id,
            pid: listed.pid ?? 0,
            folder: listed.directory ?? "",
            name: listed.name,
            isBusy: listed.state == "busy",
            // Claude Code counts the time in milliseconds.
            startedAt: Date(timeIntervalSince1970: Double(listed.startedAt ?? 0) / 1000),
            hasConversation: listed.hasConversation ?? true
        )
    }
}
