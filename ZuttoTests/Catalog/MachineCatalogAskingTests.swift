//
//  MachineCatalogAskingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a machine's catalog asks of its agent that makes, ends or starts something,
/// by the catalog's ids alone and with no window: each request whole, the number it
/// got, and what the catalog shows at once.
struct MachineCatalogAskingTests {
    private typealias Samples = MachineCatalogSamples

    private static let newWorkspace = Samples.workspace(90)
    private static let newSession = Samples.session(90)

    // MARK: A workspace with its first tab

    @Test func aWorkspaceIsAskedWithItsFirstTab() {
        var known = Samples.ready()
        let claude = CatalogClaude(id: CatalogSamples.claudeID, name: "notes")

        let asked = known.askForWorkspace(
            Self.newWorkspace,
            number: 7,
            inFolder: Samples.infra,
            withTab: Self.newSession,
            directory: "/srv/www",
            resuming: claude
        )

        #expect(asked == [
            .create(id: 1, CatalogWorkspace(id: Self.newWorkspace, number: 7, folder: Samples.infra)),
            .create(id: 2, session: Self.newSession, in: Self.newWorkspace, directory: "/srv/www", claude: claude),
        ])
        #expect(known.asked == 2)
        #expect(known.pending == [1: asked[0], 2: asked[1]])

        // It is there at once: the folder's last, with its tab, whose holder is being started.
        #expect(known.view?.siblings(in: Samples.infra).map(\.id) == [Samples.play, Samples.dns, Self.newWorkspace])
        #expect(known.view?.workspace(Self.newWorkspace)?.number == 7)
        #expect(Samples.sessions(in: Self.newWorkspace, of: known) == [Self.newSession])
        #expect(known.isStarting(Self.newSession))
    }

    @Test func aWorkspaceThatNamesNoFolderOrDirectoryIsAtTheTopLevelAndStartsAtHome() {
        var known = Samples.ready(asked: 41)

        let asked = known.askForWorkspace(Self.newWorkspace, number: 5, withTab: Self.newSession)

        #expect(asked == [
            .create(id: 42, CatalogWorkspace(id: Self.newWorkspace, number: 5)),
            .create(id: 43, session: Self.newSession, in: Self.newWorkspace),
        ])
        #expect(known.asked == 43)
        #expect(known.view?.siblings(in: nil).map(\.id) == [Samples.work, Samples.infra, Samples.lab, Samples.empty, Self.newWorkspace])
    }

    // MARK: A tab

    @Test(arguments: [nil, 0, 1, 3] as [Int?])
    func aTabIsAskedAtAPlaceOrAtTheEnd(_ index: Int?) {
        var known = Samples.ready()

        let asked = known.askForTab(Self.newSession, in: Samples.work, directory: "/tmp", at: index)

        #expect(asked == .create(id: 1, session: Self.newSession, in: Samples.work, directory: "/tmp", at: index))
        #expect(known.pending == [1: asked])

        var expected = [Samples.session(1), Samples.session(2), Samples.session(3)]

        expected.insert(Self.newSession, at: index ?? 3)

        #expect(Samples.sessions(in: Samples.work, of: known) == expected)
        #expect(known.isStarting(Self.newSession))
    }

    /// A directory longer than the agent takes would have the whole request refused:
    /// the shell starts at home.
    @Test func aDirectoryLongerThanTheAgentTakesIsLeftOut() {
        let longest = "/" + String(repeating: "a", count: CatalogLimits.directoryBytes - 1)
        let tooLong = longest + "a"
        let wide = "/" + String(repeating: "é", count: CatalogLimits.directoryBytes / 2)

        #expect(MachineCatalog.fitting(nil) == nil)
        #expect(MachineCatalog.fitting("/tmp") == "/tmp")
        #expect(MachineCatalog.fitting(longest) == longest)
        #expect(MachineCatalog.fitting(tooLong) == nil)
        #expect(MachineCatalog.fitting(wide) == nil)

        var known = Samples.ready()

        #expect(known.askForTab(Self.newSession, in: Samples.work, directory: tooLong) == .create(id: 1, session: Self.newSession, in: Samples.work))
        #expect(known.askForTab(Samples.session(91), in: Samples.work, directory: longest).directory == longest)
        #expect(known.askForWorkspace(Self.newWorkspace, number: 9, withTab: Samples.session(92), directory: tooLong).map(\.directory) == [nil, nil])
    }

    // MARK: Closing

    @Test func tabsAreClosedEachByItselfInTheOrderGiven() {
        var known = Samples.ready()

        let asked = known.askToClose(sessions: [Samples.session(3), Samples.session(1)], in: Samples.work)

        #expect(asked == [
            .close(id: 1, workspace: Samples.work, session: Samples.session(3)),
            .close(id: 2, workspace: Samples.work, session: Samples.session(1)),
        ])
        #expect(known.pending == [1: asked[0], 2: asked[1]])
        #expect(Samples.sessions(in: Samples.work, of: known) == [Samples.session(2)])

        // The pane that went leaves its split to the other one, which is a tab of its own then.
        #expect(known.view?.split(Samples.pair) == nil)
        #expect(known.view?.split(Samples.triple) != nil)
    }

    @Test func aPaneThatClosesLeavesTheRestOfItsSplit() {
        var known = Samples.ready()

        #expect(known.askToClose(sessions: [Samples.session(8)], in: Samples.play) == [.close(id: 1, workspace: Samples.play, session: Samples.session(8))])
        #expect(known.view?.split(Samples.triple)?.sessions == [Samples.session(7), Samples.session(9)])
    }

    /// A close is asked whatever the catalog shows, also of a session it does not
    /// have any more: the agent takes that as done.
    @Test func aCloseIsAskedAlsoOfWhatTheCatalogDoesNotShow() {
        var known = Samples.ready()
        let before = known.view

        #expect(known.askToClose(sessions: [Samples.session(77)], in: Samples.work) == [.close(id: 1, workspace: Samples.work, session: Samples.session(77))])
        #expect(known.view?.sessions == before?.sessions)

        #expect(known.askToClose(sessions: [], in: Samples.work).isEmpty)
        #expect(known.asked == 1)
    }

    @Test func aWorkspaceIsClosedWithItsSessions() {
        var known = Samples.ready()

        let asked = known.askToClose(workspace: Samples.play)

        #expect(asked == .close(id: 1, workspace: Samples.play))
        #expect(asked.onlyIfEmpty == nil)
        #expect(known.pending == [1: asked])
        #expect(known.view?.workspace(Samples.play) == nil)
        #expect(Samples.sessions(in: Samples.play, of: known).isEmpty)
        #expect(known.view?.split(Samples.triple) == nil)
    }

    /// Closed only if the agent finds it empty: one with a session stays, with the
    /// session, and an empty one goes.
    @Test func aWorkspaceClosedOnlyIfEmptyKeepsASession() {
        var known = Samples.ready()

        let asked = known.askToClose(workspace: Samples.deep, onlyIfEmpty: true)

        #expect(asked == .close(id: 1, workspace: Samples.deep, onlyIfEmpty: true))
        #expect(known.view?.workspace(Samples.deep) != nil)
        #expect(Samples.sessions(in: Samples.deep, of: known) == [Samples.session(10)])

        // Its tab closed first, as a phone closes a workspace: then it is empty, and goes.
        var emptied = Samples.ready()
        let requests = emptied.askToClose(sessions: [Samples.session(10)], in: Samples.deep) + [emptied.askToClose(workspace: Samples.deep, onlyIfEmpty: true)]

        #expect(requests == [
            .close(id: 1, workspace: Samples.deep, session: Samples.session(10)),
            .close(id: 2, workspace: Samples.deep, onlyIfEmpty: true),
        ])
        #expect(emptied.view?.workspace(Samples.deep) == nil)
    }

    // MARK: Starting again

    @Test func aSessionThatEndedIsStartedAgainOnce() {
        var known = Samples.ready(asked: 3)

        let asked = known.askToRestart(Samples.session(5))

        #expect(asked == .restart(id: 4, session: Samples.session(5)))
        #expect(known.pending == [4: .restart(id: 4, session: Samples.session(5))])
        #expect(known.isStarting(Samples.session(5)))

        // Its start is asked and not answered yet: it is not asked a second time.
        #expect(known.askToRestart(Samples.session(5)) == nil)
        #expect(known.asked == 4)
    }

    @Test func nothingIsStartedAgainThatTheCatalogDoesNotShowAsEnded() {
        var known = Samples.ready()

        #expect(known.askToRestart(Samples.session(4)) == nil)
        #expect(known.askToRestart(Samples.session(77)) == nil)
        #expect(known.asked == 0)
        #expect(known.pending.isEmpty)

        // Before the first snapshot nothing is known to have ended.
        var fresh = MachineCatalog(seed: CatalogWindowSamples.seed)

        #expect(fresh.askToRestart(Samples.session(5)) == nil)
        #expect(fresh.asked == 0)
    }

    /// A session the catalog shows as ended whose `create` is asked and not answered
    /// is being started all the same, as after a reconnection: it is not asked a
    /// `restart` beside it.
    @Test func aSessionBeingMadeIsNotStartedAgain() {
        var known = Samples.ready(asked: 1)

        known.pending[1] = .create(id: 1, session: Samples.session(5), in: Samples.lab)

        #expect(known.view?.session(Samples.session(5))?.state == .ended)
        #expect(known.askToRestart(Samples.session(5)) == nil)
        #expect(known.asked == 1)
        #expect(known.pending.count == 1)
    }
}
