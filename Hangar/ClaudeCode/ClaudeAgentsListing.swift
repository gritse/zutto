//
//  ClaudeAgentsListing.swift
//  Hangar
//

import Foundation

/// Asks Claude Code itself: it runs `claude agents --json`, which lists every running
/// session with its process and its id. Claude Code's documentation names that command
/// as the way to read its sessions from outside.
///
/// The executable it runs is the one of the running program, so that it does not depend
/// on where `claude` is on the search path, which an app does not share with a shell.
/// It runs with the config folder of that program too: a Claude Code with another folder
/// lists other sessions.
///
/// Whether a session can be resumed is read from Claude Code's files: a session with a
/// conversation has a transcript, `<session id>.jsonl`, in one of the folders under
/// `projects` in the config folder.
///
/// Neither question can hold the app up: Claude Code is ended when it does not answer
/// in time, or when the task that asks is cancelled, and a folder that does not answer
/// in time counts as one that tells nothing.
final class ClaudeAgentsListing: ClaudeSessionListing {
    /// How long Claude Code has to answer. It takes a fraction of a second.
    private static let timeout = Duration.seconds(5)

    /// How long the look for a transcript may take. Past it nothing can be told.
    private static let transcriptLimit = Duration.seconds(1)

    /// Where Claude Code keeps its files when it is told nothing.
    private let defaultConfigFolder: URL

    init(defaultConfigFolder: URL = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude")) {
        self.defaultConfigFolder = defaultConfigFolder
    }

    func session(of program: RunningProgram) async throws(ClaudeSessionError) -> ClaudeSession? {
        let configFolder = program.claudeConfigFolder
        let output = try await run(program.executable, configFolder: configFolder)

        guard let id = try ClaudeAgentsOutput.sessionID(ofProcess: program.pid, in: output) else {
            return nil
        }

        return ClaudeSession(id: id, configFolder: configFolder)
    }

    /// With no running Claude Code to take the executable from, `claude` is looked for
    /// on the app's search path and in the places it is usually installed in.
    func runningSessions() async throws(ClaudeSessionError) -> [RunningClaudeSession] {
        guard let executable = ClaudeExecutable.path(environment: ProcessInfo.processInfo.environment) else {
            throw .notInstalled
        }

        let output = try await run(executable, configFolder: nil)

        // A `claude` that could not start, for want of the `node` it runs on for
        // example, prints nothing where the list should be.
        guard !output.isEmpty else {
            throw .couldNotRun(reason: String(localized: "It printed nothing."))
        }

        var sessions = try ClaudeAgentsOutput.runningSessions(in: output)

        // A session that never got a prompt cannot be resumed.
        for index in sessions.indices {
            sessions[index].hasConversation = await canResume(ClaudeSession(id: sessions[index].id))
        }

        return sessions
    }

    func canResume(_ session: ClaudeSession) async -> Bool {
        let configFolder = session.configFolder.map { URL(fileURLWithPath: $0) } ?? defaultConfigFolder
        let id = session.id
        let (answers, continuation) = AsyncStream.makeStream(of: Bool.self)

        // Detached and not waited for: the config folder comes from the saved layout and
        // may be on a volume that does not answer. Such a look cannot be cancelled, and
        // waiting for it is the very delay the limit is there to prevent.
        Task.detached {
            continuation.yield(Self.hasTranscript(of: id, in: configFolder) ?? true)
        }

        Task {
            try? await Task.sleep(for: Self.transcriptLimit)

            continuation.yield(true)
        }

        // Whichever comes first decides: the look, or the limit running out.
        for await answer in answers {
            return answer
        }

        return true
    }

    /// Whether Claude Code keeps a conversation for the session in the config folder, or
    /// `nil` when that cannot be told: without the folder of conversations, Claude Code
    /// may keep them elsewhere by now. It may block on a volume that does not answer.
    nonisolated static func hasTranscript(of id: String, in configFolder: URL) -> Bool? {
        let projects = configFolder.appending(path: "projects")

        guard let folders = try? FileManager.default.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil) else {
            return nil
        }

        return folders.contains { folder in
            FileManager.default.fileExists(atPath: folder.appending(path: "\(id).jsonl").path)
        }
    }

    /// Runs the listing and returns what it printed.
    ///
    /// - Parameter configFolder: The config folder to list the sessions of, or `nil`
    ///   for the one Claude Code has when it is told nothing.
    private func run(_ executable: String, configFolder: String?) async throws(ClaudeSessionError) -> Data {
        // The folder is the program's, not the app's: the app may have been started
        // with one of its own.
        var environment = ProcessInfo.processInfo.environment

        environment[ClaudeSession.configFolderVariable] = configFolder
        environment["PATH"] = ClaudeExecutable.searchPath(for: executable, appPath: environment["PATH"])

        do {
            return try await ProcessRunner.output(
                of: executable,
                arguments: ["agents", "--json"],
                environment: environment,
                timeout: Self.timeout
            )
        } catch {
            throw .couldNotRun(reason: error.message)
        }
    }
}
