//
//  OnThisMac.swift
//  HangarTests
//

@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

// Short ways for a test to say "on this Mac", which the app's own code always says in
// full: there nothing takes it for granted, so that nothing is started here by an
// oversight for a tab that belongs on another machine. Most tests are about tabs on
// this Mac and say nothing else.

/// Applies an action to the tabs of a workspace on this Mac.
@discardableResult
func tabsReduce(
    workspace: inout Workspace,
    config: Config,
    action: TabsAction
) -> (effects: [TabsEffect], closeRequest: TabsCloseRequest?, catalogChange: CatalogTabChange?) {
    tabsReduce(workspace: &workspace, config: config, host: .thisMac, action: action)
}

/// Adds a tab to a workspace on this Mac: one whose shell is the app's, or, for a
/// test of the tabs on the relay, one behind it, as a catalog's tab is, whose session
/// is started as such. The app adds none behind the relay on this Mac itself.
@discardableResult
func addTab(to workspace: inout Workspace, directory: String?, behindRelay: Bool) -> [TabsEffect] {
    let effects = addTab(to: &workspace, directory: directory, on: .thisMac)

    guard behindRelay, let index = workspace.tabs.indices.last else {
        return effects
    }

    workspace.tabs[index].relay = TabRelay()

    return effects.map { effect in
        guard case .startSession(let id, _, let place) = effect else {
            return effect
        }

        return .startSession(id, workspace.tabs[index].shellKind, on: place)
    }
}

/// Closes tabs of a workspace on this Mac.
@discardableResult
func closeTabs(_ ids: [WorkspaceTab.ID], keeping kept: WorkspaceTab.ID?, in workspace: inout Workspace) -> [TabsEffect] {
    closeTabs(ids, keeping: kept, in: &workspace, on: .thisMac)
}

/// Hands tabs to a workspace on this Mac.
@discardableResult
func receiveTabs(_ tabs: [WorkspaceTab], in workspace: inout Workspace, config: Config) -> [TabsEffect] {
    receiveTabs(tabs, in: &workspace, config: config, host: .thisMac)
}

/// The effects that end what a tab on this Mac runs.
func endSession(of tab: WorkspaceTab) -> [TabsEffect] {
    endSession(of: tab, on: .thisMac)
}

extension TabsEffect {
    static func startSession(_ tab: WorkspaceTab.ID, _ shell: TabShellKind) -> TabsEffect {
        .startSession(tab, shell, on: .thisMac)
    }

    static func rejoinSession(_ tab: WorkspaceTab.ID, _ session: SessionID) -> TabsEffect {
        .rejoinSession(tab, session, on: .thisMac)
    }

    static func endSessionNow(_ tab: WorkspaceTab.ID, _ session: SessionID) -> TabsEffect {
        .endSessionNow(tab, session, on: .thisMac)
    }
}

extension FakeTerminalSessions.Call {
    static func start(_ tab: WorkspaceTab.ID, shell: TabShellKind, directory: String?) -> FakeTerminalSessions.Call {
        .start(tab, shell: shell, directory: directory, on: .thisMac)
    }

    static func rejoin(_ tab: WorkspaceTab.ID, session: SessionID) -> FakeTerminalSessions.Call {
        .rejoin(tab, session: session, on: .thisMac)
    }

    static func endNow(_ tab: WorkspaceTab.ID, session: SessionID) -> FakeTerminalSessions.Call {
        .endNow(tab, session: session, on: .thisMac)
    }
}

@MainActor
extension TerminalSessionManaging {
    func start(_ tab: WorkspaceTab.ID, shell: TabShellKind, config: Config, directory: String?) {
        start(tab, shell: shell, config: config, directory: directory, on: .thisMac)
    }

    func rejoin(_ tab: WorkspaceTab.ID, session: SessionID, config: Config) {
        rejoin(tab, session: session, config: config, on: .thisMac)
    }

    func endNow(_ tab: WorkspaceTab.ID, session: SessionID) {
        endNow(tab, session: session, on: .thisMac)
    }
}

extension WorkspacesAction {
    /// Moves workspaces among those on this Mac.
    static func moveWorkspaces(_ ids: [Workspace.ID], before target: Workspace.ID?) -> WorkspacesAction {
        .moveWorkspaces(ids, before: target, in: .thisMac)
    }
}

extension WorkspaceTab {
    /// What a tab on this Mac shows while it has neither a name nor a terminal title.
    func fallbackLabel(position: Int, isNumbered: Bool) -> String {
        fallbackLabel(position: position, isNumbered: isNumbered, onMachine: nil)
    }
}

@MainActor
extension SessionLoss {
    /// What a tab on this Mac says in its terminal.
    var message: String {
        message(onThisMac: true)
    }
}

@MainActor
extension SessionClient {
    /// A client for a session on this Mac, without a connection yet.
    convenience init(hello: WireHello = .current, requiring requiredFeatures: [String] = []) {
        self.init(hello: hello, requiring: requiredFeatures, isOnThisMac: true)
    }

    /// A client for a session on this Mac, on a connection that is there already.
    convenience init(transport: any WireTransport, hello: WireHello = .current) {
        self.init(transport: transport, hello: hello, isOnThisMac: true)
    }
}
