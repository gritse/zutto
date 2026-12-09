//
//  WorkspacesState+CatalogClaudeImport.swift
//  Hangar
//

import Foundation
import HangarRelay

// The import of Claude Code sessions that run outside Hangar, while this Mac's tabs
// are its agent's catalog: the sheet is the same, but the list comes from the agent,
// which alone knows which sessions are its own (`claude_sessions`), and each ticked
// session is a workspace of the catalog whose tab the agent has resume it (`create`
// with `claude`), always, as the person asked for it. The import's own reducer
// decides as it does for the old view; what it asks for is asked of the agent here.

nonisolated extension WorkspacesState {
    /// Why "Import Claude Code Sessions…" cannot be used now, or `nil` when it can:
    /// with this Mac's tabs its catalog's, its agent lists the sessions, and is asked
    /// nothing before it answers.
    var claudeImportUnavailable: String? {
        guard usesCatalogOnThisMac, catalog.machines[.thisMac]?.phase != .ready || !mayAskForSessions(on: .thisMac) else {
            return nil
        }

        return String(localized: "Hangar Agent on this Mac is not reached yet: see the note on This Mac.")
    }

    /// How long after the launch the first launch's offer may still be made.
    static let offerTime = Duration.seconds(20)

    /// Carries out an action of the import through this Mac's agent.
    mutating func importClaudeSessionsThroughAgent(_ action: ClaudeImportAction) -> [WorkspacesEffect] {
        if action == .offerExpired {
            claudeImportOfferDue = false

            return []
        }

        // Nothing is asked of an agent that does not answer: the sheet says why.
        guard action != .requested && action != .confirmed || claudeImportUnavailable == nil else {
            return []
        }

        // The import is told about the tabs the window has now, before "Import" adds any.
        let result = claudeImportReduce(claudeImport: &claudeImport, ownTabs: allTabs, action: action)
        var effects: [WorkspacesEffect] = []

        for effect in result.effects {
            switch effect {
            case .list:
                effects += askAgentForClaudeSessions()

            // Nobody waits for the answer any more: it is dropped when it comes.
            case .cancelListing:
                catalog.machines[.thisMac]?.claudeListing = nil

            case .expireOffer:
                effects.append(.claudeImport(effect))
            }
        }

        return effects + askForCatalogWorkspaces(resuming: result.imported)
    }

    /// Hands the import what this Mac's agent answered.
    mutating func takeClaudeSessions(_ answer: CatalogClaudeAnswer) -> [WorkspacesEffect] {
        let action: ClaudeImportAction

        switch answer {
        case .listed(let sessions):
            action = .listed(sessions.map(RunningClaudeSession.init(listed:)), ownProcesses: [])

        case .refused(SessionExitStatus.usage):
            action = .listFailed(message: String(localized: "Hangar Agent on this Mac is too old to list Claude Code sessions. The next update of Hangar brings a newer one."))

        case .refused(CatalogReply.claudeNotFoundStatus):
            action = .listFailed(message: String(localized: "Hangar Agent found no Claude Code on its search path or where Claude Code is usually installed (~/.local/bin, Homebrew, npm, nvm, Volta, asdf, mise, bun, MacPorts, Nix)."))

        case .refused:
            action = .listFailed(message: ClaudeSessionError.couldNotRun(reason: String(localized: "It did not answer Hangar Agent in time.")).message)

        case .notReached:
            action = .listFailed(message: String(localized: "Hangar Agent on this Mac is not reached: see the note on This Mac."))
        }

        return importClaudeSessionsThroughAgent(action)
    }

    /// Offers the import on the first launch, once this Mac's agent answers.
    mutating func offerClaudeImportThroughAgent() -> [WorkspacesEffect] {
        guard claudeImportOfferDue, catalog.machines[.thisMac]?.phase == .ready, mayAskForSessions(on: .thisMac) else {
            return []
        }

        claudeImportOfferDue = false

        return importClaudeSessionsThroughAgent(.firstLaunch)
    }

    /// Asks this Mac's agent which sessions run outside its catalog, or says that it
    /// cannot be asked.
    private mutating func askAgentForClaudeSessions() -> [WorkspacesEffect] {
        guard var known = catalog.machines[.thisMac], known.phase == .ready else {
            return takeClaudeSessions(.notReached)
        }

        known.asked += 1
        known.claudeListing = known.asked
        catalog.machines[.thisMac] = known

        return [.catalog(.send(.thisMac, .claudeSessions(id: known.asked)))]
    }

    /// Asks for a workspace of the catalog for each session, after the existing ones,
    /// its tab in the session's folder, resuming it, and selects the first. The
    /// sessions keep running where they are: Hangar ends nothing.
    private mutating func askForCatalogWorkspaces(resuming sessions: [RunningClaudeSession]) -> [WorkspacesEffect] {
        var effects: [WorkspacesEffect] = []
        var first: Workspace.ID?

        let resumed = Set((catalog.machines[.thisMac]?.view?.sessions ?? []).compactMap { $0.claude.flatMap { CatalogClaude.canonical($0.id) } })

        // A session the catalog resumes already is not brought over again.
        for session in sessions where !resumed.contains(CatalogClaude.canonical(session.id) ?? session.id) {
            let claude = CatalogClaude(id: session.id, name: session.name)
            let asked = askForCatalogWorkspace(on: .thisMac, directory: session.folder, resuming: claude)

            guard !asked.isEmpty else {
                continue
            }

            effects += asked
            first = first ?? selection
        }

        if let first {
            selection = first
        }

        return effects
    }
}
