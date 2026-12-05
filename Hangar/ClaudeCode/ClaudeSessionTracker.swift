//
//  ClaudeSessionTracker.swift
//  Hangar
//

import os

/// Finds out which Claude Code session runs in a tab, and whether the session a tab came
/// back with can be resumed. It carries out what the tabs reducer asks for, and reports
/// each answer as an action for the tabs.
///
/// It owns what such a question needs while it is on its way: the wait before it is
/// asked, the task that asks, and the rule for asking again.
final class ClaudeSessionTracker {
    /// How long after Claude Code's last report its session is asked for, unless a test
    /// says otherwise. Claude Code lists a session, or its new id after `/clear`, up to
    /// about a second after it reports.
    static let usualDelay = Duration.milliseconds(1500)

    /// How many times a session that is not listed is asked for before giving up.
    private static let attempts = 3

    /// Receives each answer, as the action that tells the tabs of the tab's workspace.
    var onAnswer: (WorkspaceTab.ID, TabsAction) -> Void = { _, _ in }

    private let listing: any ClaudeSessionListing
    private let foregroundProgram: (WorkspaceTab.ID) -> RunningProgram?
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "ClaudeCode")

    /// How long to wait before asking, and before asking again for a session Claude
    /// Code did not list yet.
    private let delay: Duration

    /// The wait before each tab's question. Reports that follow each other end in one
    /// question.
    private let waits: Debouncer<WorkspaceTab.ID>

    /// The question about each tab's session that is on its way. A tab has one at a
    /// time: a newer report ends the one before it, so that an old answer cannot come
    /// in after a new one.
    private var lookups: [WorkspaceTab.ID: Task<Void, Never>] = [:]

    /// The tab each check of a session that came back answers for, by the check's number.
    /// A tab that moves to another workspace while its check is on its way is answered
    /// under its new id. An answered check is taken out.
    private(set) var checks: [Int: WorkspaceTab.ID] = [:]

    /// How many checks have been asked for so far. Each check is numbered from it.
    private var checkCount = 0

    /// How many questions and checks have not come to their end yet, answered,
    /// dropped or cancelled: each is counted from the moment its task is made until
    /// that task is over.
    private var tasksUnderWay = 0

    /// - Parameters:
    ///   - listing: What tells which session a running Claude Code is in.
    ///   - foregroundProgram: The program in the foreground of a tab's terminal, or
    ///     `nil` when its shell sits at the prompt.
    ///   - delay: How long after Claude Code's last report its session is asked for.
    init(
        listing: any ClaudeSessionListing,
        foregroundProgram: @escaping (WorkspaceTab.ID) -> RunningProgram?,
        delay: Duration = ClaudeSessionTracker.usualDelay
    ) {
        self.listing = listing
        self.foregroundProgram = foregroundProgram
        self.delay = delay
        self.waits = Debouncer(delay: delay)
    }

    /// Whether nothing is on its way: no question waits to be asked, none is being
    /// answered, and no check is out. Whoever has to know that everything asked so far
    /// has been answered or dropped waits for this, as a test does, and not for an
    /// amount of time: how long an answer takes depends on what else the Mac is doing.
    ///
    /// It goes by the tasks themselves and not by what is kept about them: a question
    /// that was cancelled counts until its task has found that out, so that nothing
    /// that was dropped can still ask or answer afterwards.
    var isIdle: Bool {
        waits.isIdle && tasksUnderWay == 0
    }

    /// Asks which Claude Code session runs in the tab, a moment from now. A question
    /// that is already on its way is ended: this report is newer than what it will hear.
    ///
    /// - Parameter known: The session the tab has now. Only another one is reported.
    func find(in tab: WorkspaceTab.ID, known: ClaudeSession?) {
        lookups.removeValue(forKey: tab)?.cancel()

        waits.schedule(tab) { [weak self] in
            self?.startLookup(in: tab, known: known)
        }
    }

    /// Finds out whether the session a tab came back with can be resumed, and reports
    /// the answer. The look goes through files, so it is not waited for here.
    func check(_ session: ClaudeSession, of tab: WorkspaceTab.ID) {
        checkCount += 1

        let check = checkCount

        checks[check] = tab
        tasksUnderWay += 1

        Task {
            defer {
                tasksUnderWay -= 1
            }

            let canResume = await listing.canResume(session)

            guard let tab = checks.removeValue(forKey: check) else {
                return
            }

            onAnswer(tab, .claudeSessionChecked(tab, canResume: canResume))
        }
    }

    /// Ends the questions about a tab's session that are on their way, for a tab that
    /// closed, or for the old id of one that moved to another workspace.
    func forget(_ tab: WorkspaceTab.ID) {
        waits.cancel(tab)
        lookups.removeValue(forKey: tab)?.cancel()
    }

    /// Follows a tab that moved to another workspace, under a new id. The question about
    /// its running session is ended, as for a tab that closed: the tabs reducer asks it
    /// again under the new id. A check of the session the tab came back with answers under
    /// the new id, so that the session is still brought back.
    func move(_ tab: WorkspaceTab.ID, to newTab: WorkspaceTab.ID) {
        forget(tab)

        for (check, checked) in checks where checked == tab {
            checks[check] = newTab
        }
    }

    private func startLookup(in tab: WorkspaceTab.ID, known: ClaudeSession?) {
        tasksUnderWay += 1

        lookups[tab] = Task { [weak self] in
            defer {
                self?.tasksUnderWay -= 1
            }

            await self?.lookUp(in: tab, known: known)

            // A lookup that was ended has been replaced or forgotten already.
            guard !Task.isCancelled else {
                return
            }

            self?.lookups[tab] = nil
        }
    }

    /// Asks Claude Code which session the program in the tab's foreground runs, and
    /// reports a session the tab does not have yet.
    ///
    /// Claude Code can be behind: it lists a session a moment after it starts, and
    /// goes on listing the old one a moment after `/clear`. So a session that is not
    /// listed is asked for a few times, and an answer that changes nothing is asked for
    /// once more. A failure is named in the log, and the tab keeps what it had.
    private func lookUp(in tab: WorkspaceTab.ID, known: ClaudeSession?) async {
        var heardNothingNew = false

        for _ in 0..<Self.attempts {
            // Only Claude Code's own executable is run. Over `ssh`, for example, the
            // status comes from another machine and the program here is `ssh`.
            guard !Task.isCancelled, let program = foregroundProgram(tab), program.isClaudeCodeExecutable else {
                return
            }

            let found: ClaudeSession?

            do {
                found = try await listing.session(of: program)
            } catch {
                // A question that was ended on purpose did not go wrong.
                if !Task.isCancelled {
                    logger.error("\(error.message, privacy: .public)")
                }

                return
            }

            // A newer report took this question's place while it was being answered.
            guard !Task.isCancelled else {
                return
            }

            if let found {
                guard found == known else {
                    onAnswer(tab, .claudeSessionFound(tab, found))

                    return
                }

                guard !heardNothingNew else {
                    return
                }

                heardNothingNew = true
            }

            try? await Task.sleep(for: delay)
        }
    }
}
