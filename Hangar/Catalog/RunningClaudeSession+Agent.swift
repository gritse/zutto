//
//  RunningClaudeSession+Agent.swift
//  Hangar
//

import Foundation
import HangarRelay

nonisolated extension RunningClaudeSession {
    /// A session as this Mac's agent lists it for the import. Whether it holds a
    /// conversation is the agent's to tell when it resumes it, so it is taken to.
    init(listedByAgent listed: CatalogClaudeSession) {
        self.init(
            id: listed.id,
            pid: listed.pid ?? 0,
            folder: listed.directory ?? "",
            name: listed.name,
            isBusy: listed.state == "busy",
            // Claude Code counts the time in milliseconds.
            startedAt: Date(timeIntervalSince1970: Double(listed.startedAt ?? 0) / 1000)
        )
    }
}
