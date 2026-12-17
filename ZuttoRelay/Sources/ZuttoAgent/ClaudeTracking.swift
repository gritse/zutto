//
//  ClaudeTracking.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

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

    /// How long each `claude` has to list its sessions for an import, and all of
    /// them together: the agent answers a connection's requests in order, so an
    /// import holds the window's other requests up that long at most.
    nonisolated static let usualListingLimit = Duration.seconds(2)
    nonisolated static let usualListingBudget = Duration.seconds(4)

    /// Where `claude` is looked for an import: on the agent's search path, then
    /// where it is usually installed (`ClaudeCodeProgram.searchFolders`).
    var searchFolders: @Sendable () -> [String] = {
        ClaudeCodeProgram.searchFolders(environment: ProcessInfo.processInfo.environment)
    }

    /// Whether a path is a program that can be run; a test's own in tests.
    var isExecutable: @Sendable (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }

    /// The executable of the last Claude Code seen in front of a session, which an
    /// import tries after the folders.
    var seenExecutable: String?

    /// Where Claude Code keeps its files when it is told nothing, for whether a
    /// listed session holds a conversation: in the home folder the sessions' shells
    /// have, the environment's first (`usualClaudeFolder`).
    var claudeFolder = usualClaudeFolder

    /// Where Claude Code keeps its files when it is told nothing: in the home folder
    /// the environment says, as the sessions' shells have it, or else the account's.
    nonisolated static var usualClaudeFolder: URL {
        let home = ProcessInfo.processInfo.environment["HOME"].flatMap { $0.hasPrefix("/") ? $0 : nil } ?? NSHomeDirectory()

        return URL(fileURLWithPath: home).appending(path: ".claude")
    }

    var listingLimit = usualListingLimit
    var listingBudget = usualListingBudget

    /// What a Claude Code in front of a session is asked through, in order, from its
    /// executable and its process (`askers(of:process:)`).
    var askers: @Sendable (String, Int32) -> [String] = { executable, pid in
        ClaudeTracking.askers(of: executable, process: pid)
    }

    /// What lists the session a Claude Code runs: the files it is asked through, the
    /// first that answers, and its process.
    var list: @Sendable ([String], Int32) async -> ClaudeCodeProgram.Listed? = { executables, pid in
        await ClaudeTracking.listed(byFirstOf: executables, process: pid, within: usualTimeLimit)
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

            seenExecutable = executable

            let listed = await list(await Self.askers(askers, of: executable, process: pid), pid)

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

        // The id names a file and ends up in a shell: only a UUID is taken.
        guard let id = CatalogClaude.canonical(claude.id) else {
            return nil
        }

        let folder = claude.configFolder.map { URL(fileURLWithPath: $0) } ?? Self.usualClaudeFolder

        let hasConversation = await TimeLimit.result(within: Self.transcriptLimit) {
            ClaudeCodeProgram.hasTranscript(of: id, in: folder) ?? true
        }

        return ClaudeCodeProgram.command(id: id, configFolder: claude.configFolder, resuming: hasConversation ?? true)
    }

    /// Asks a Claude Code which session its process runs, with the config folder
    /// Claude Code has when it is told nothing.
    nonisolated static func listed(by executable: String, process pid: Int32, within limit: Duration) async -> ClaudeCodeProgram.Listed? {
        await listed(byFirstOf: [executable], process: pid, within: limit)
    }

    /// Asks which session a Claude Code's process runs through each file in turn,
    /// each within the limit, until one prints a list: a file that is gone, or a
    /// `claude` that cannot start, prints none.
    nonisolated static func listed(byFirstOf executables: [String], process pid: Int32, within limit: Duration) async -> ClaudeCodeProgram.Listed? {
        for executable in executables {
            guard !Task.isCancelled else {
                return nil
            }

            if let output = await listing(by: executable, within: limit), !output.isEmpty {
                return ClaudeCodeProgram.listed(ofProcess: pid, in: output)
            }
        }

        return nil
    }

    /// What a Claude Code in front of a session is asked through, worked out on no
    /// actor: whether the file is gone and where `claude` is looked for are asked of
    /// the file system.
    @concurrent
    nonisolated private static func askers(
        _ askers: @Sendable (String, Int32) -> [String],
        of executable: String,
        process pid: Int32
    ) async -> [String] {
        askers(executable, pid)
    }

    /// What a Claude Code in front of a session is asked through, in order: its
    /// executable, or, once its file is gone from its path, as Claude Code's updater
    /// removes the version it replaced while that one runs, what the system keeps
    /// the process's program as, on Linux, which is the version the process runs;
    /// then `claude` where it is looked for. Never both of the first two: while the
    /// file is there they are the same program, and one that hangs would hold the
    /// look up for its time limit twice. Each of them lists the sessions of every
    /// version that runs.
    nonisolated static func askers(of executable: String, process pid: Int32) -> [String] {
        askers(
            of: executable,
            isGone: Platform.programIsGone(of: pid),
            running: Platform.runningProgram(of: pid),
            found: ClaudeCodeProgram.executable(environment: ProcessInfo.processInfo.environment)
        )
    }

    /// The same from what the system said: whether the executable's file is gone,
    /// what the process's program can be started from, and the `claude` found.
    nonisolated static func askers(of executable: String, isGone: Bool, running: String?, found: String?) -> [String] {
        let all = isGone ? [running, found] : [executable, found]
        var askers: [String] = []

        for asker in all.compactMap({ $0 }) where !askers.contains(asker) {
            askers.append(asker)
        }

        return askers
    }
}
