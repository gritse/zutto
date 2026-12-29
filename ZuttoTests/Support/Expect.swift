//
//  Expect.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient

// Helpers for reducer tests that check all of what one action did: the whole state
// afterwards and every effect, in order. A change the test did not name fails it.

/// Applies one action to a window's state and checks everything it did.
///
/// - Parameters:
///   - effects: Every effect the action must return, in order.
///   - changes: Turns the state before the action into the state expected after it.
///     Left out, the action must change nothing.
func expect(
    _ action: WorkspacesAction,
    on state: inout WorkspacesState,
    effects expected: [WorkspacesEffect] = [],
    sourceLocation: SourceLocation = #_sourceLocation,
    changes: (inout WorkspacesState) -> Void = { _ in }
) {
    var expectedState = state

    changes(&expectedState)

    let effects = workspacesReduce(state: &state, action: action)

    #expect(state == expectedState, sourceLocation: sourceLocation)
    #expect(effects == expected, sourceLocation: sourceLocation)
}

/// Applies what choosing a command sends in this state, as its menu item does, and
/// checks everything it did. A command that would do nothing must change nothing.
func expect(
    command: AppCommand,
    on state: inout WorkspacesState,
    effects expected: [WorkspacesEffect] = [],
    sourceLocation: SourceLocation = #_sourceLocation,
    changes: (inout WorkspacesState) -> Void = { _ in }
) {
    var expectedState = state

    changes(&expectedState)

    let effects = workspacesReduce(state: &state, command: command)

    #expect(state == expectedState, sourceLocation: sourceLocation)
    #expect(effects == expected, sourceLocation: sourceLocation)
}

/// Applies what choosing a command sends in this state. A command that would do
/// nothing there sends nothing.
@discardableResult
func workspacesReduce(state: inout WorkspacesState, command: AppCommand) -> [WorkspacesEffect] {
    guard let action = command.action(in: state) else {
        return []
    }

    return workspacesReduce(state: &state, action: action)
}

/// Applies one action to the closing of the window and checks everything it did.
///
/// - Parameters:
///   - tabs: Every tab of the window.
///   - effects: Every effect the action must return, in order.
///   - toClose: What the action must hand to the window to close. Left out, it must
///     hand over nothing.
///   - changes: Turns the closing before the action into the one expected after it.
///     Left out, the action must change nothing.
func expect(
    _ action: ClosingAction,
    on closing: inout ClosingState,
    tabs: [WorkspaceTab.ID] = [],
    effects expected: [ClosingEffect] = [],
    toClose expectedTarget: CloseTarget? = nil,
    sourceLocation: SourceLocation = #_sourceLocation,
    changes: (inout ClosingState) -> Void = { _ in }
) {
    var expectedClosing = closing

    changes(&expectedClosing)

    let result = closingReduce(closing: &closing, tabs: tabs, action: action)

    #expect(closing == expectedClosing, sourceLocation: sourceLocation)
    #expect(result.effects == expected, sourceLocation: sourceLocation)
    #expect(result.toClose == expectedTarget, sourceLocation: sourceLocation)
}

/// Applies one action to where the window is with its saved layout, and checks
/// everything it did.
///
/// - Parameters:
///   - tabs: Every tab of the window.
///   - effects: Every effect the action must return, in order.
///   - step: What the action must hand to the window to do. Left out, it must hand
///     over nothing.
///   - phase: The phase expected after the action. Left out, the action must leave
///     the phase as it is.
func expect(
    _ action: LayoutAction,
    on phase: inout LayoutPhase,
    tabs: [WorkspaceTab.ID] = [],
    effects expected: [LayoutEffect] = [],
    step expectedStep: LayoutStep? = nil,
    phase expectedPhase: LayoutPhase? = nil,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    let phaseBefore = phase
    let result = layoutReduce(phase: &phase, tabs: tabs, action: action)

    #expect(phase == expectedPhase ?? phaseBefore, sourceLocation: sourceLocation)
    #expect(result.effects == expected, sourceLocation: sourceLocation)
    #expect(result.step == expectedStep, sourceLocation: sourceLocation)
}

/// Applies one action to the import of Claude Code sessions and checks everything it did.
///
/// - Parameters:
///   - ownTabs: The window's own tabs.
///   - effects: Every effect the action must return, in order.
///   - imports: Every session the action must hand over to be brought into the window,
///     in order.
///   - changes: Turns the import before the action into the one expected after it.
///     Left out, the action must change nothing.
func expect(
    _ action: ClaudeImportAction,
    on claudeImport: inout ClaudeImport?,
    ownTabs: [WorkspaceTab] = [],
    effects expected: [ClaudeImportEffect] = [],
    imports expectedImports: [RunningClaudeSession] = [],
    sourceLocation: SourceLocation = #_sourceLocation,
    changes: (inout ClaudeImport?) -> Void = { _ in }
) {
    var expectedImport = claudeImport

    changes(&expectedImport)

    let result = claudeImportReduce(claudeImport: &claudeImport, ownTabs: ownTabs, action: action)

    #expect(claudeImport == expectedImport, sourceLocation: sourceLocation)
    #expect(result.effects == expected, sourceLocation: sourceLocation)
    #expect(result.imported == expectedImports, sourceLocation: sourceLocation)
}

/// Applies one action to the recent directories and checks everything it did.
///
/// - Parameters:
///   - effects: Every effect the action must return, in order.
///   - chosen: The directory the action must hand to the window to start a workspace
///     in. Left out, it must hand over none.
///   - changes: Turns the recent directories before the action into those expected after
///     it. Left out, the action must change nothing.
func expect(
    _ action: RecentDirectoriesAction,
    on recents: inout RecentDirectoriesState,
    effects expected: [RecentDirectoriesEffect] = [],
    chosen expectedChoice: RecentDirectory? = nil,
    sourceLocation: SourceLocation = #_sourceLocation,
    changes: (inout RecentDirectoriesState) -> Void = { _ in }
) {
    var expectedRecents = recents

    changes(&expectedRecents)

    let result = recentDirectoriesReduce(recents: &recents, action: action)

    #expect(recents == expectedRecents, sourceLocation: sourceLocation)
    #expect(result.effects == expected, sourceLocation: sourceLocation)
    #expect(result.chosen == expectedChoice, sourceLocation: sourceLocation)
}

/// Applies one action to the search of a tab and checks everything it did.
///
/// - Parameters:
///   - effects: Every effect the action must return, in order.
///   - changes: Turns the search before the action into the one expected after it.
///     Left out, the action must change nothing.
func expect(
    _ action: SearchAction,
    on search: inout TabSearch?,
    effects expected: [SearchEffect] = [],
    sourceLocation: SourceLocation = #_sourceLocation,
    changes: (inout TabSearch?) -> Void = { _ in }
) {
    var expectedSearch = search

    changes(&expectedSearch)

    let effects = searchReduce(search: &search, action: action)

    #expect(search == expectedSearch, sourceLocation: sourceLocation)
    #expect(effects == expected, sourceLocation: sourceLocation)
}

/// Closes tabs of a workspace without asking, as the window does once it has asked,
/// and checks everything that did.
///
/// - Parameters:
///   - kept: The tab the others were closed around, which is selected afterwards.
///   - effects: Every effect the closing must return, in order.
///   - changes: Turns the workspace before into the one expected after. Left out, the
///     closing must change nothing.
func expectClosing(
    _ tabs: [WorkspaceTab.ID],
    keeping kept: WorkspaceTab.ID? = nil,
    on workspace: inout Workspace,
    effects expected: [TabsEffect] = [],
    sourceLocation: SourceLocation = #_sourceLocation,
    changes: (inout Workspace) -> Void = { _ in }
) {
    var expectedWorkspace = workspace

    changes(&expectedWorkspace)

    let effects = closeTabs(tabs, keeping: kept, in: &workspace)

    #expect(workspace == expectedWorkspace, sourceLocation: sourceLocation)
    #expect(effects == expected, sourceLocation: sourceLocation)
}

/// Applies one action to the tabs of a workspace and checks everything it did.
///
/// - Parameters:
///   - host: Where the workspace's tabs run. Left out, this Mac.
///   - effects: Every effect the action must return, in order.
///   - closeRequest: The tabs the action must hand to the window to close. Left out,
///     it must hand over none.
///   - changes: Turns the workspace before the action into the one expected after it.
///     Left out, the action must change nothing.
func expect(
    _ action: TabsAction,
    on workspace: inout Workspace,
    config: Config = Config(),
    host: WorkspaceHost = .thisMac,
    effects expected: [TabsEffect] = [],
    closeRequest expectedRequest: TabsCloseRequest? = nil,
    sourceLocation: SourceLocation = #_sourceLocation,
    changes: (inout Workspace) -> Void = { _ in }
) {
    var expectedWorkspace = workspace

    changes(&expectedWorkspace)

    let result = tabsReduce(workspace: &workspace, config: config, host: host, action: action)

    #expect(workspace == expectedWorkspace, sourceLocation: sourceLocation)
    #expect(result.effects == expected, sourceLocation: sourceLocation)
    #expect(result.closeRequest == expectedRequest, sourceLocation: sourceLocation)
}

/// Applies one action to what the window knows of the catalogs and checks everything
/// it did.
///
/// - Parameters:
///   - changes: What the action must hand back, effects included, but for the
///     machine it names, which is the action's. Left out, nothing.
///   - state: Turns the part before the action into the one expected after it. Left
///     out, the action must change nothing.
func expect(
    _ action: CatalogAction,
    on catalog: inout CatalogState,
    changes expected: CatalogChanges = CatalogChanges(),
    sourceLocation: SourceLocation = #_sourceLocation,
    state: (inout CatalogState) -> Void = { _ in }
) {
    var expectedCatalog = catalog

    state(&expectedCatalog)

    let changes = catalogReduce(catalog: &catalog, action: action)

    // The changes name the machine the action is about, always: two Macs' catalogs
    // may have the same sessions (`CatalogChanges.machine`).
    var named = expected

    named.machine = action.machine

    #expect(catalog == expectedCatalog, sourceLocation: sourceLocation)
    #expect(changes == named, sourceLocation: sourceLocation)
}
