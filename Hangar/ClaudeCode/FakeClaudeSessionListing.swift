//
//  FakeClaudeSessionListing.swift
//  Hangar
//

/// Stands in for Claude Code in previews and tests: it answers from a table and runs
/// nothing.
final class FakeClaudeSessionListing: ClaudeSessionListing {
    /// The id of the session each process pretends to run, by process id. A process
    /// that is not listed has none.
    var sessions: [Int32: String] = [:]

    /// The ids of the sessions that pretend to hold no conversation. Every other
    /// session can be resumed.
    var emptySessions: Set<String> = []

    /// The sessions that pretend to run on the Mac.
    var running: [RunningClaudeSession] = []

    /// When set, every question fails with it.
    var error: ClaudeSessionError?

    /// While set, a question for the running sessions gets no answer until
    /// `answerHeldQuestions()` is called. The answer is what ran when it was asked.
    var holdsAnswers = false

    /// How many questions for the running sessions wait for their answer.
    var heldQuestions: Int {
        held.count
    }

    private var held: [CheckedContinuation<Void, Never>] = []

    /// Every program the fake was asked about, in order.
    private(set) var asked: [RunningProgram] = []

    func session(of program: RunningProgram) async throws(ClaudeSessionError) -> ClaudeSession? {
        asked.append(program)

        if let error {
            throw error
        }

        return sessions[program.pid].map { ClaudeSession(id: $0, configFolder: program.claudeConfigFolder) }
    }

    func runningSessions() async throws(ClaudeSessionError) -> [RunningClaudeSession] {
        var running = running

        for index in running.indices where emptySessions.contains(running[index].id) {
            running[index].hasConversation = false
        }

        if holdsAnswers {
            await withCheckedContinuation { held.append($0) }
        }

        if let error {
            throw error
        }

        return running
    }

    /// Answers the questions that were held, in the order they were asked.
    func answerHeldQuestions() {
        let waiting = held

        held = []

        for question in waiting {
            question.resume()
        }
    }

    func canResume(_ session: ClaudeSession) async -> Bool {
        !emptySessions.contains(session.id)
    }
}
