//
//  CatalogKeeper+Claude.swift
//  Hangar Agent
//

import Foundation
import HangarRelay

// The Claude Code session that runs in a session, which a new shell of it resumes:
// asked of Claude Code a moment after the program in the session reported (OSC 7501),
// when the program in its terminal's foreground is Claude Code's own executable,
// and written into the catalog (`CatalogSession.claude`). Claude Code with a config
// folder of its own (`CLAUDE_CONFIG_DIR`) is not asked yet: it lists its sessions
// only with that folder.
//
// A session whose program went quiet with no Claude Code in front has none any
// more. One whose holder ended keeps its own, and `restart` types the command that
// resumes it into the new shell.

extension CatalogKeeper {
    /// How long the look for a conversation to resume may take: past it, the
    /// session is taken to have one, and Claude Code says for itself.
    nonisolated static let transcriptLimit = Duration.seconds(1)

    /// Asks a moment from now which Claude Code session runs in a session.
    func lookForClaude(in id: String) {
        claudeLookup.ask(for: id) { [weak self] in
            await self?.findClaude(in: id)
        }
    }

    /// The line that resumes a session's Claude Code session in a new shell: Claude
    /// Code started anew when the session holds no conversation.
    nonisolated static func resuming(_ claude: CatalogClaude) async -> String? {
        let folder = claude.configFolder.map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude")
        let id = claude.id

        let hasConversation = await TimeLimit.result(within: transcriptLimit) {
            ClaudeCodeProgram.hasTranscript(of: id, in: folder) ?? true
        }

        return ClaudeCodeProgram.command(id: id, configFolder: claude.configFolder, resuming: hasConversation ?? true)
    }

    /// Claude Code can be behind: it lists a session a moment after it starts, and
    /// goes on listing the old one a moment after `/clear`. So a session that is not
    /// listed is asked for a few times, and an answer that changes nothing is asked
    /// for once more.
    private func findClaude(in id: String) async {
        var heardNothingNew = false

        for _ in 0..<ClaudeLookup.attempts {
            guard !Task.isCancelled, !isClosed, let session = catalog.session(id), let holder = holding.holder(at: session.socket) else {
                return
            }

            let now = lookAtHolder(holder)

            guard let now, now.atPrompt == false, let executable = now.executable, let pid = now.pid,
                ClaudeCodeProgram.isClaudeCode(executable: executable)
            else {
                // No Claude Code in front, and nothing reported: it is over.
                if statuses[id] == nil, session.claude != nil {
                    set(claude: nil, of: id)
                }

                return
            }

            let listed = await claudeLookup.list(executable, pid)

            guard !Task.isCancelled else {
                return
            }

            if let found = listed?.sessionId {
                let claude = CatalogClaude(id: found, name: listed?.name)

                guard catalog.session(id)?.claude == claude else {
                    set(claude: claude, of: id)

                    return
                }

                guard !heardNothingNew else {
                    return
                }

                heardNothingNew = true
            }

            try? await Task.sleep(for: claudeLookup.delay)
        }
    }

    private func set(claude: CatalogClaude?, of id: String) {
        var changed = catalog

        guard let event = changed.set(claude: claude, session: id) else {
            return
        }

        log.notice("The Claude Code session of session \(id) is \(claude?.id ?? "none")")

        _ = commit(changed, events: [event])
    }
}
