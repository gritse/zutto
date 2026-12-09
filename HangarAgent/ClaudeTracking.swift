//
//  ClaudeTracking.swift
//  Hangar Agent
//

import Foundation
import HangarRelay

/// Claude Code's session in a session of the catalog (`SessionProgramTracking`): asked
/// of Claude Code when the program in the terminal's foreground is its own executable
/// (`ClaudeCodeProgram`), and resumed with `claude --resume <id>`.
///
/// A report asks only when the session has no Claude Code session yet, when Claude
/// Code is idle, as it is again after `/clear`, which starts a new session without
/// changing what it reports, and when nothing is reported any more: its id changes
/// only then. Claude Code lists a session about a second after it starts, so the
/// question waits that long, and asks again, a few times, while it is not listed.
///
/// `claude agents --json` runs as `ProgramOutput` runs a program: within a time
/// limit, killed with what it started when it does not end in time or the look is
/// dropped. Claude Code with a config folder of its own (`CLAUDE_CONFIG_DIR`) is not
/// asked yet: only the folder it has when told nothing.
@MainActor
final class ClaudeTracking: SessionProgramTracking {
    nonisolated static let usualDelay = Duration.milliseconds(1500)

    /// How many times a session that is not listed is asked for.
    nonisolated static let attempts = 3

    /// How long `claude` has to answer. It takes a fraction of a second.
    nonisolated static let usualTimeLimit = Duration.seconds(5)

    /// How long the look for a conversation to resume may take: past it, the session
    /// is taken to have one, and Claude Code says for itself.
    nonisolated static let transcriptLimit = Duration.seconds(1)

    var delay = usualDelay

    /// What finds `claude` for an import, with no Claude Code in front to take it
    /// from: on the agent's search path, then where it is usually installed.
    var findExecutable: @Sendable () -> String? = {
        ClaudeCodeProgram.executable(environment: ProcessInfo.processInfo.environment)
    }

    /// How long `claude` has to list its sessions for an import.
    var listingLimit = usualTimeLimit

    /// What lists the session a Claude Code runs: its executable and its process.
    var list: @Sendable (String, Int32) async -> ClaudeCodeProgram.Listed? = { executable, pid in
        await ClaudeTracking.listed(by: executable, process: pid, within: usualTimeLimit)
    }

    func asks(after records: [CatalogProgramStatus], isNew: Bool, in session: CatalogSession) -> Bool {
        let isIdle = records.contains { $0.id.isEmpty && $0.state == "idle" }

        return (isNew || isIdle) && (session.claude == nil || isIdle || records.isEmpty)
    }

    func find(looking look: @escaping @MainActor () -> TrackedSession?) async -> CatalogSession? {
        for _ in 0..<Self.attempts {
            guard !Task.isCancelled, let now = look() else {
                return nil
            }

            guard let facts = now.facts, facts.atPrompt == false, let executable = facts.executable, let pid = facts.pid,
                ClaudeCodeProgram.isClaudeCode(executable: executable)
            else {
                // No Claude Code in front, and nothing reported: it is over.
                guard !now.isReporting, now.session.claude != nil else {
                    return nil
                }

                var session = now.session

                session.claude = nil

                return session
            }

            let listed = await list(executable, pid)

            guard !Task.isCancelled else {
                return nil
            }

            if let id = listed?.sessionId {
                var session = now.session

                session.claude = CatalogClaude(id: id, name: listed?.name)

                return session.claude == now.session.claude ? nil : session
            }

            try? await Task.sleep(for: delay)
        }

        return nil
    }

    /// Claude Code started anew when the session holds no conversation.
    func resumeLine(for session: CatalogSession) async -> String? {
        guard let claude = session.claude else {
            return nil
        }

        let folder = claude.configFolder.map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude")
        let id = claude.id

        let hasConversation = await TimeLimit.result(within: Self.transcriptLimit) {
            ClaudeCodeProgram.hasTranscript(of: id, in: folder) ?? true
        }

        return ClaudeCodeProgram.command(id: id, configFolder: claude.configFolder, resuming: hasConversation ?? true)
    }

    /// Asks a Claude Code which session its process runs, with the config folder
    /// Claude Code has when it is told nothing.
    nonisolated static func listed(by executable: String, process pid: Int32, within limit: Duration) async -> ClaudeCodeProgram.Listed? {
        let output = await listing(by: executable, within: limit)

        return output.flatMap { ClaudeCodeProgram.listed(ofProcess: pid, in: $0) }
    }

    /// What `claude agents --json` prints, with the config folder Claude Code has
    /// when it is told nothing, or `nil` when it did not answer.
    nonisolated static func listing(by executable: String, within limit: Duration) async -> Data? {
        var environment = ProcessInfo.processInfo.environment

        environment[ClaudeCodeProgram.configFolderVariable] = nil
        environment["PATH"] = ClaudeCodeProgram.searchPath(for: executable, callerPath: environment["PATH"])

        return await ProgramOutput.of(
            executable,
            arguments: ClaudeCodeProgram.listingArguments,
            environment: environment,
            within: limit
        )
    }
}
