//
//  ClaudeImportLister.swift
//  Hangar
//

import os

/// Asks Claude Code which sessions run on the Mac, for the import, and reports the
/// answer as an action for the import. It carries out what the import's reducer asks for.
///
/// It owns the question while it is on its way. There is one at a time: a newer
/// question ends the one before it, and so does the import when its sheet closes. The
/// answer to a question nobody waits for any more is never reported.
final class ClaudeImportLister {
    /// Receives the answer, as the action that tells the import.
    var onAnswer: (ClaudeImportAction) -> Void = { _ in }

    private let listing: any ClaudeSessionListing
    private let foregroundProgram: (WorkspaceTab.ID) -> RunningProgram?
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "ClaudeImport")

    /// The question that is on its way, or the last one that was answered.
    private var question: Task<Void, Never>?

    /// How many questions have not come to their end yet, answered or dropped.
    private var questionsUnderWay = 0

    /// Whether no question is on its way: every one that was asked has been answered
    /// or dropped. A test waits for this, and not for an amount of time.
    var isIdle: Bool {
        questionsUnderWay == 0
    }

    /// - Parameters:
    ///   - listing: What tells which Claude Code sessions run.
    ///   - foregroundProgram: The program in the foreground of a tab's terminal, or
    ///     `nil` when its shell sits at the prompt.
    init(listing: any ClaudeSessionListing, foregroundProgram: @escaping (WorkspaceTab.ID) -> RunningProgram?) {
        self.listing = listing
        self.foregroundProgram = foregroundProgram
    }

    /// Asks which sessions run, and reports them with the processes of Hangar's own
    /// tabs, so that what is in Hangar already can be told apart. Claude Code is run to
    /// ask, so the answer is not waited for here.
    ///
    /// - Parameter ownTabs: Hangar's tabs. The processes in their foreground are looked
    ///   up when the answer is there.
    /// - Returns: The question. A test waits for it; nothing else needs it.
    @discardableResult
    func list(ownTabs: [WorkspaceTab.ID]) -> Task<Void, Never> {
        question?.cancel()
        questionsUnderWay += 1

        let question = Task { [weak self] in
            guard let self else {
                return
            }

            await ask(ownTabs: ownTabs)

            questionsUnderWay -= 1
        }

        self.question = question

        return question
    }

    /// Says that the first launch's offer expired, after a wait. Not counted as a
    /// question: nothing waits for it.
    func expireOffer(after wait: Duration) {
        Task { [weak self] in
            try? await Task.sleep(for: wait)

            self?.onAnswer(.offerExpired)
        }
    }

    /// Ends the question that is on its way. Its answer is not reported.
    func cancel() {
        question?.cancel()
        question = nil
    }

    private func ask(ownTabs: [WorkspaceTab.ID]) async {
        do throws(ClaudeSessionError) {
            let running = try await listing.runningSessions()

            // The sheet closed, or was opened anew, while Claude Code answered.
            guard !Task.isCancelled else {
                return
            }

            let ownProcesses = Set(ownTabs.compactMap { foregroundProgram($0)?.pid })

            onAnswer(.listed(running, ownProcesses: ownProcesses))
        } catch {
            // A question that was ended on purpose did not go wrong.
            guard !Task.isCancelled else {
                return
            }

            logger.error("\(error.message, privacy: .public)")
            onAnswer(.listFailed(message: error.message))
        }
    }
}
