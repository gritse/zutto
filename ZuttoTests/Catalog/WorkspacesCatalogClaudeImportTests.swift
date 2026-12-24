//
//  WorkspacesCatalogClaudeImportTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The import of Claude Code sessions while this Mac's tabs are its catalog's: this
/// Mac's agent lists the sessions (`claude_sessions`), and each one brought over is a
/// workspace of the catalog whose tab the agent resumes it in (`create` with
/// `claude`).
struct WorkspacesCatalogClaudeImportTests {
    private static let outside = CatalogClaudeSession(
        id: "7f8091a2-1111-4222-8333-944455556666",
        name: "fix the build",
        directory: "/Users/me/src",
        state: "busy",
        startedAt: 1_765_000_000_000,
        pid: 4001
    )

    /// A window whose agent answered, with the sheet asked for: `claude_sessions` is
    /// request 2.
    private static func asking() -> WorkspacesState {
        var state = CatalogWindowSamples.mirrored()

        workspacesReduce(state: &state, action: .claudeImport(.requested))

        return state
    }

    @Test func askingForTheImportAsksThisMacsAgent() {
        var state = CatalogWindowSamples.mirrored()

        expect(.claudeImport(.requested), on: &state, effects: [.catalog(.send(.thisMac, .claudeSessions(id: 2)))]) {
            $0.claudeImport = ClaudeImport()
            $0.catalog.machines[.thisMac]?.asked = 2
            $0.catalog.machines[.thisMac]?.claudeListing = 2
        }
    }

    @Test func theAgentsListIsTheSheets() {
        var state = Self.asking()
        let reply = CatalogReply.claudeSessions(id: 2, [Self.outside], revision: 3)

        expect(.catalog(.replied(.thisMac, reply)), on: &state) {
            $0.claudeImport = ClaudeImport(phase: .loaded, sessions: [RunningClaudeSession(listed: Self.outside)])
            $0.catalog.machines[.thisMac]?.claudeListing = nil
        }

        #expect(state.claudeImport?.sessions.first?.folder == "/Users/me/src")
        #expect(state.claudeImport?.sessions.first?.isBusy == true)
    }

    @Test func importAsksForAWorkspaceThatResumesEachTickedSession() throws {
        var state = Self.asking()

        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .claudeSessions(id: 2, [Self.outside], revision: 3))))
        workspacesReduce(state: &state, action: .claudeImport(.setTicked(Self.outside.id, true)))

        let effects = workspacesReduce(state: &state, action: .claudeImport(.confirmed))
        let requests = CatalogWindowSamples.sent(effects)
        let session = try #require(requests.last?.session)
        let added = try #require(state.workspaces.first { $0.tabs.contains { $0.relay?.session?.name == session } })

        #expect(requests.map(\.ask) == [CatalogRequest.createWord, CatalogRequest.createWord])
        #expect(requests.last?.directory == "/Users/me/src")
        #expect(requests.last?.claude == CatalogClaude(id: Self.outside.id, name: "fix the build"))
        #expect(state.claudeImport == nil)
        #expect(state.selection == added.id)
        #expect(added.catalog != nil)
    }

    @Test func anAgentTooOldToListSaysSoInTheSheet() {
        var state = Self.asking()

        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .refused(id: 2))))

        guard case .failed(let message) = state.claudeImport?.phase else {
            Issue.record("the sheet does not say why")

            return
        }

        #expect(message.contains("too old"))
        #expect(state.catalog.machines[.thisMac]?.claudeListing == nil)
    }

    @Test func noClaudeOnThisMacIsSaid() {
        var state = Self.asking()
        let reply = CatalogReply(id: 2, status: CatalogReply.claudeNotFoundStatus)

        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, reply)))

        guard case .failed(let message) = state.claudeImport?.phase else {
            Issue.record("the sheet does not say why")

            return
        }

        #expect(message.contains("found no Claude Code"))
    }

    /// A session that one of the catalog's resumes already is not asked for again.
    @Test func importLeavesOutASessionTheCatalogResumes() {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions[0].claude = CatalogClaude(id: Self.outside.id.uppercased())

        var state = CatalogWindowSamples.mirrored(catalog)

        workspacesReduce(state: &state, action: .claudeImport(.requested))
        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .claudeSessions(id: 2, [Self.outside], revision: 3))))
        workspacesReduce(state: &state, action: .claudeImport(.setTicked(Self.outside.id, true)))

        #expect(CatalogWindowSamples.sent(workspacesReduce(state: &state, action: .claudeImport(.confirmed))).isEmpty)
        #expect(state.claudeImport == nil)
    }

    /// An imported session the agent refuses, as one resumes it already, leaves no
    /// empty workspace: the workspace is asked to close while it is empty.
    @Test func aRefusedImportClosesItsEmptyWorkspace() throws {
        var state = Self.asking()

        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .claudeSessions(id: 2, [Self.outside], revision: 3))))
        workspacesReduce(state: &state, action: .claudeImport(.setTicked(Self.outside.id, true)))

        let requests = CatalogWindowSamples.sent(workspacesReduce(state: &state, action: .claudeImport(.confirmed)))
        let workspace = try #require(requests.first?.workspace)
        let refused = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .notApplicable(id: requests[1].id, "resumed already"))))
        let close = CatalogWindowSamples.sent(refused).first { $0.ask == CatalogRequest.closeWord }

        #expect(close?.workspace == workspace)
        #expect(close?.onlyIfEmpty == true)
        #expect(!state.workspaces.contains { $0.catalog?.workspace == workspace })
    }

    /// While the agent does not answer, Import is disabled and says why, and is
    /// not carried out.
    @Test func importWaitsForTheAgent() {
        var state = Self.asking()

        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .claudeSessions(id: 2, [Self.outside], revision: 3))))
        workspacesReduce(state: &state, action: .claudeImport(.setTicked(Self.outside.id, true)))
        state.catalog.machines[.thisMac]?.phase = .connecting

        #expect(state.claudeImportSheet?.importUnavailable != nil)
        #expect(state.claudeImportSheet?.canImport == false)
        #expect(workspacesReduce(state: &state, action: .claudeImport(.confirmed)).isEmpty)
        #expect(state.claudeImport?.ticked == [Self.outside.id])
    }

    /// The first launch's offer is made soon after the launch, or not at all.
    @Test func theFirstLaunchsOfferExpires() {
        var state = CatalogWindowSamples.connected()

        state.claudeImportOfferDue = true

        expect(.claudeImport(.offerExpired), on: &state) {
            $0.claudeImportOfferDue = false
        }
    }

    /// A new connection asks again what the import waits for, with its id.
    @Test func aNewConnectionAsksAgain() {
        var state = Self.asking()
        let effects = workspacesReduce(state: &state, action: .catalog(.connected(.thisMac, seed: CatalogWindowSamples.seed, build: .tests)))

        #expect(CatalogWindowSamples.sent(effects).contains(.claudeSessions(id: 2)))
    }

    /// An agent given up answers nothing any more: the sheet says so.
    @Test func anAgentGivenUpEndsTheWait() {
        var state = Self.asking()

        workspacesReduce(state: &state, action: .catalog(.unreachable(.thisMac, .agentNotRunning)))

        #expect(state.claudeImport?.phase == .failed(message: String(localized: "Zutto Agent on this Mac is not reached: see the note on This Mac.")))
        #expect(state.catalog.machines[.thisMac]?.claudeListing == nil)
    }

    /// The answer to a sheet that was closed is dropped.
    @Test func theAnswerToAClosedSheetIsDropped() {
        var state = Self.asking()

        workspacesReduce(state: &state, action: .claudeImport(.cancelled))

        #expect(state.catalog.machines[.thisMac]?.claudeListing == nil)

        expect(.catalog(.replied(.thisMac, .claudeSessions(id: 2, [Self.outside], revision: 3))), on: &state) { _ in }
    }

    /// While this Mac's agent has not answered, the item is greyed out and says why;
    /// once it has, and in a window of the old view, it can be used.
    @Test func theItemWaitsForThisMacsAgent() {
        var waiting = CatalogWindowSamples.connected()

        #expect(!AppCommand.importClaudeSessions.isEnabled(in: waiting))
        #expect(waiting.claudeImportUnavailable != nil)
        #expect(workspacesReduce(state: &waiting, action: .claudeImport(.requested)).isEmpty)
        #expect(waiting.claudeImport == nil)

        #expect(AppCommand.importClaudeSessions.isEnabled(in: CatalogWindowSamples.mirrored()))
        #expect(AppCommand.importClaudeSessions.isEnabled(in: WorkspacesState()))
        #expect(WorkspacesState().claudeImportUnavailable == nil)
    }

    /// The first launch offers the import once this Mac's agent answers, without a
    /// sheet until there is a session to offer.
    @Test func theFirstLaunchAsksTheAgentOnceItAnswers() {
        var state = CatalogWindowSamples.connected()

        state.claudeImportOfferDue = true
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(CatalogSamples.catalog(revision: 3)))))

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: 3))))
        let listing = state.catalog.machines[.thisMac]?.claudeListing

        #expect(CatalogWindowSamples.sent(effects).contains(.claudeSessions(id: listing ?? 0)))
        #expect(state.claudeImport == ClaudeImport(phase: .probing))
        #expect(!state.claudeImportOfferDue)

        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .claudeSessions(id: listing, [], revision: 3))))

        #expect(state.claudeImport == nil)
    }
}
