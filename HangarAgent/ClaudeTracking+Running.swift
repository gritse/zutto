//
//  ClaudeTracking+Running.swift
//  Hangar Agent
//

import Foundation
import HangarRelay

// The Claude Code sessions that run on this Mac, for an import (`claude_sessions`):
// `claude` is looked for in the folders the app looks in with no Claude Code at hand,
// and the executable of the last Claude Code seen in a session is one more try; each
// is asked as a session's tracking asks it (`ProgramOutput`: its own process group,
// a time limit, killed when the look is cancelled), the next tried when one does not
// answer, all of them within a budget. Whether each holds a conversation is read from
// its transcript, within the transcript's limit for all of them.

extension ClaudeTracking {
    func running() async -> Result<[CatalogClaudeSession], ProgramListingFailure> {
        let folders = searchFolders()
        var candidates = folders.map { ($0 as NSString).appendingPathComponent("claude") }.filter(isExecutable)

        if let seen = seenExecutable, !candidates.contains(seen), isExecutable(seen) {
            candidates.append(seen)
        }

        guard !candidates.isEmpty else {
            return .failure(.notFound(searched: folders))
        }

        let clock = ContinuousClock()
        let deadline = clock.now + listingBudget

        for executable in candidates {
            let left = deadline - clock.now

            guard left > .zero, !Task.isCancelled else {
                break
            }

            // A `claude` that could not start, for want of the `node` it runs on for
            // example, prints nothing where the list should be.
            guard let output = await Self.listing(by: executable, within: min(listingLimit, left)), !output.isEmpty,
                let running = ClaudeCodeProgram.running(in: output)
            else {
                continue
            }

            return .success(await withConversations(running))
        }

        return .failure(.noAnswer)
    }

    /// The sessions, each saying whether its transcript is there, when that can be
    /// told in time.
    private func withConversations(_ sessions: [CatalogClaudeSession]) async -> [CatalogClaudeSession] {
        let folder = claudeFolder
        let ids = sessions.map { CatalogClaude.canonical($0.id) }

        let found = await TimeLimit.result(within: Self.transcriptLimit) {
            ids.map { id in id.flatMap { ClaudeCodeProgram.hasTranscript(of: $0, in: folder) } }
        }

        var told = sessions

        for index in told.indices {
            told[index].hasConversation = found?[index]
        }

        return told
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
