//
//  Expect.swift
//  HangarTests
//

import Testing
@testable import Hangar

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

/// Applies one action to the import of Claude Code sessions and checks everything it did.
///
/// - Parameters:
///   - sessionsInHangar: The ids of the sessions Hangar's own tabs are known to have.
///   - effects: Every effect the action must return, in order.
///   - changes: Turns the import before the action into the one expected after it.
///     Left out, the action must change nothing.
func expect(
    _ action: ClaudeImportAction,
    on claudeImport: inout ClaudeImport?,
    sessionsInHangar: Set<RunningClaudeSession.ID> = [],
    effects expected: [ClaudeImportEffect] = [],
    sourceLocation: SourceLocation = #_sourceLocation,
    changes: (inout ClaudeImport?) -> Void = { _ in }
) {
    var expectedImport = claudeImport

    changes(&expectedImport)

    let effects = claudeImportReduce(claudeImport: &claudeImport, sessionsInHangar: sessionsInHangar, action: action)

    #expect(claudeImport == expectedImport, sourceLocation: sourceLocation)
    #expect(effects == expected, sourceLocation: sourceLocation)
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

/// Applies one action to the tabs of a workspace and checks everything it did.
///
/// - Parameters:
///   - effects: Every effect the action must return, in order.
///   - changes: Turns the workspace before the action into the one expected after it.
///     Left out, the action must change nothing.
func expect(
    _ action: TabsAction,
    on workspace: inout Workspace,
    config: Config = Config(),
    effects expected: [TabsEffect] = [],
    sourceLocation: SourceLocation = #_sourceLocation,
    changes: (inout Workspace) -> Void = { _ in }
) {
    var expectedWorkspace = workspace

    changes(&expectedWorkspace)

    let effects = tabsReduce(workspace: &workspace, config: config, action: action)

    #expect(workspace == expectedWorkspace, sourceLocation: sourceLocation)
    #expect(effects == expected, sourceLocation: sourceLocation)
}
