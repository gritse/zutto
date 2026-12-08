//
//  ClaudeLookup.swift
//  Hangar Agent
//

import Foundation
import HangarRelay

/// The questions to Claude Code about which of its sessions runs in a session of the
/// catalog: one at a time for each, a moment after the program in it last reported
/// (`CatalogKeeper+Claude.swift`). Claude Code lists a session, or its new id after
/// `/clear`, up to about a second after it reports.
///
/// `claude agents --json` is run as `ProgramOutput` runs a program: within a time
/// limit, killed with what it started when it does not end in time or the question
/// is dropped, and with nothing left behind.
@MainActor
final class ClaudeLookup {
    nonisolated static let usualDelay = Duration.milliseconds(1500)

    /// How many times a session that is not listed is asked for.
    nonisolated static let attempts = 3

    /// How long `claude` has to answer. It takes a fraction of a second.
    nonisolated static let usualTimeLimit = Duration.seconds(5)

    /// How long after a report the question is asked, and between two tries.
    var delay = usualDelay

    /// What lists the session a Claude Code runs: its executable and its process.
    var list: @Sendable (String, Int32) async -> ClaudeCodeProgram.Listed? = { executable, pid in
        await ClaudeLookup.listed(by: executable, process: pid, within: usualTimeLimit)
    }

    /// The question on its way for each session, and its number.
    private var lookups: [String: (number: Int, task: Task<Void, Never>)] = [:]

    private var count = 0

    /// Whether no question is on its way.
    var isIdle: Bool {
        lookups.isEmpty
    }

    /// Asks a moment from now, in place of a question on its way for the session.
    func ask(for id: String, _ asking: @escaping @MainActor () async -> Void) {
        forget(id)
        count += 1

        let number = count

        let task = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)

            if !Task.isCancelled {
                await asking()
            }

            if self?.lookups[id]?.number == number {
                self?.lookups[id] = nil
            }
        }

        lookups[id] = (number, task)
    }

    /// Drops the question on its way for a session.
    func forget(_ id: String) {
        lookups.removeValue(forKey: id)?.task.cancel()
    }

    /// Asks a Claude Code which session its process runs, with the config folder
    /// Claude Code has when it is told nothing.
    nonisolated static func listed(by executable: String, process pid: Int32, within limit: Duration) async -> ClaudeCodeProgram.Listed? {
        var environment = ProcessInfo.processInfo.environment

        environment[ClaudeCodeProgram.configFolderVariable] = nil
        environment["PATH"] = ClaudeCodeProgram.searchPath(for: executable, callerPath: environment["PATH"])

        let output = await ProgramOutput.of(
            executable,
            arguments: ClaudeCodeProgram.listingArguments,
            environment: environment,
            within: limit
        )

        return output.flatMap { ClaudeCodeProgram.listed(ofProcess: pid, in: $0) }
    }
}
