//
//  ListedMachineTakeBackTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Taking back is for one attach, the one the person asked for: it starts at once, or
/// not at all.
struct ListedMachineTakeBackTests {
    private typealias M = ListedMachineSamples

    /// What is asked about one tab's session and its find bar, in order.
    private static func tabsEffects(_ effects: [WorkspacesEffect], about tab: WorkspaceTab.ID) -> [TabsEffect] {
        effects.compactMap { effect in
            switch effect {
            case .tabs(.letGoOfSession(tab)), .tabs(.takeBack(tab)), .tabs(.attachSession(tab, _, _)), .tabs(.rejoinSession(tab, _, _)), .tabs(.search(_, in: tab)):
                if case .tabs(let tabs) = effect { tabs } else { nil }

            default:
                nil
            }
        }
    }

    /// What the window asks of the tab's terminal, whole and in order: let go, take
    /// back, attach.
    @Test func takeBackLetsGoAndAttachesAtOnceTakingTheSessionBack() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tab, .reconnect), in: workspace.id))

        #expect(Self.tabsEffects(effects, about: tab) == [
            .letGoOfSession(tab),
            .takeBack(tab),
            .attachSession(tab, socket: CatalogSamples.session.socket, on: M.work),
        ])
        #expect(state.selectedWorkspace?.tabs[id: tab]?.relay?.phase == .rejoining)
    }

    /// A find bar that is open over the tab closes first.
    @Test func takeBackClosesTheFindBarBeforeItLetsGo() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)
        workspacesReduce(state: &state, action: .tabs(.search(.start, in: tab), in: workspace.id))

        #expect(state.selectedWorkspace?.tabs[id: tab]?.search != nil)

        let effects = Self.tabsEffects(workspacesReduce(state: &state, action: .tabs(.tab(tab, .reconnect), in: workspace.id)), about: tab)
        let search = try #require(effects.firstIndex { if case .search = $0 { true } else { false } })
        let letGo = try #require(effects.firstIndex(of: .letGoOfSession(tab)))

        #expect(search < letGo)
        #expect(effects.suffix(3) == [
            .letGoOfSession(tab),
            .takeBack(tab),
            .attachSession(tab, socket: CatalogSamples.session.socket, on: M.work),
        ])
        #expect(state.selectedWorkspace?.tabs[id: tab]?.search == nil)
    }

    /// A Take Back whose attach cannot start, as for a tab that is not on screen,
    /// leaves the tab waiting, and takes nothing back when the tab is shown later:
    /// that attach keeps another Zutto's window, as every attach nobody asked to take
    /// anything does.
    @Test func aTakeBackThatStartsNoAttachTakesNothingBackLater() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = try #require(M.thisMacsWorkspace(state)).id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        let asked = workspacesReduce(state: &state, action: .tabs(.tab(tab, .reconnect), in: workspace.id))

        #expect(Self.tabsEffects(asked, about: tab) == [.letGoOfSession(tab)])
        #expect(M.macWorkspace(state)?.tabs[id: tab]?.relay?.phase == .unattached)

        // Another Zutto's window shows the session meanwhile.
        let shownElsewhere = CatalogEvent.status([:], windows: [CatalogSamples.sessionID: "another Zutto"])

        workspacesReduce(state: &state, action: .catalog(.told(M.mac, shownElsewhere)))

        let shown = workspacesReduce(state: &state, action: .selectWorkspace(workspace.id))

        #expect(Self.tabsEffects(shown, about: tab) == [.attachSession(tab, socket: CatalogSamples.session.socket, on: M.work)])
        #expect(M.macWorkspace(state)?.tabs[id: tab]?.relay?.phase == .rejoining)
    }

    /// On this Mac, in a split: the pane another Zutto took lets go and connects
    /// again, taking its session back, and the pane beside it is left as it is.
    @Test func takeBackOfAPaneOnThisMacLetsGoAndConnectsAgain() throws {
        var state = CatalogWindowSamples.mirrored(CatalogWindowSamples.sessions(2, splits: [[1, 2]]))
        let workspace = try #require(state.workspaces.first?.id)

        workspacesReduce(state: &state, action: .selectWorkspace(workspace))

        let panes = state.shownTabsFocusedFirst

        try #require(panes.count == 2)

        for pane in panes {
            workspacesReduce(state: &state, action: .tabs(.terminal(pane, .attached(title: nil, status: nil)), in: workspace))
        }

        let taken = panes[1]
        let session = try #require(state.workspaces[id: workspace]?.tabs[id: taken]?.relay?.session)

        workspacesReduce(state: &state, action: .tabs(.terminal(taken, .sessionLost(.replaced)), in: workspace))

        #expect(state.shownPanes?.panes.first { $0.content == .taken }?.id == taken)

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(taken, .reconnect), in: workspace))

        #expect(Self.tabsEffects(effects, about: taken) == [
            .letGoOfSession(taken),
            .takeBack(taken),
            .rejoinSession(taken, session, on: .thisMac),
        ])
        #expect(Self.tabsEffects(effects, about: panes[0]).isEmpty)
        #expect(state.workspaces[id: workspace]?.tabs[id: taken]?.relay?.phase == .rejoining)
        #expect(state.workspaces[id: workspace]?.tabs[id: panes[0]]?.relay?.phase == .attached)
    }

    /// A tab that is not taken is not taken back, whatever it is told.
    @Test(arguments: [TabRelayPhase.attached, .unattached, .rejoining, .lost(.connectionLost)])
    func reconnectTakesNothingBackForATabThatWasNotTaken(phase: TabRelayPhase) throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = phase

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tab, .reconnect), in: workspace.id))

        #expect(!Self.tabsEffects(effects, about: tab).contains(.takeBack(tab)))
    }
}
