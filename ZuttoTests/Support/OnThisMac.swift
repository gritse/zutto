//
//  OnThisMac.swift
//  ZuttoTests
//

@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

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
) -> (effects: [TabsEffect], closeRequest: TabsCloseRequest?, catalogChange: CatalogTabChange?, keyboardIsThere: Bool) {
    tabsReduce(workspace: &workspace, config: config, host: .thisMac, action: action)
}

/// Adds a tab to a workspace on this Mac: one whose shell is the app's, or, for a
/// test of the tabs on the relay, one behind it, as a catalog's tab is, whose session
/// is started as such. The app adds none behind the relay on this Mac itself.
@discardableResult
func addTab(to workspace: inout Workspace, directory: String?, behindRelay: Bool) -> [TabsEffect] {
    let effects = addTab(to: &workspace, directory: directory)

    guard behindRelay, let index = workspace.tabs.indices.last else {
        return effects
    }

    workspace.tabs[index].relay = TabRelay()

    return effects.map { effect in
        guard case .startSession(let id, _) = effect else {
            return effect
        }

        return .startSession(id, workspace.tabs[index].shellKind)
    }
}

extension TabsEffect {
    static func rejoinSession(_ tab: WorkspaceTab.ID, _ session: SessionID) -> TabsEffect {
        .rejoinSession(tab, session, on: .thisMac)
    }
}

extension WorkspacesAction {
    /// Workspaces dropped before another one, or last with `nil`, at the top level of a
    /// group or in a folder of it.
    static func moveWorkspaces(
        _ ids: [Workspace.ID],
        before target: Workspace.ID?,
        on section: SidebarSection.ID = .thisMac,
        folder: String? = nil
    ) -> WorkspacesAction {
        .sidebarItemsMoved(ids.map(SidebarRowID.workspace), to: SidebarPlace(section: section, folder: folder, before: target.map(SidebarRowID.workspace)))
    }

    /// Workspaces dropped on a folder.
    static func dropWorkspaces(_ ids: [Workspace.ID], on folder: WorkspaceFolder.ID) -> WorkspacesAction {
        .sidebarItemsMoved(ids.map(SidebarRowID.workspace), to: SidebarPlace(in: folder))
    }

    /// A folder dropped at the top level of its group, before a row there or last.
    static func dropFolder(_ folder: WorkspaceFolder.ID, before target: SidebarRowID?) -> WorkspacesAction {
        .sidebarItemsMoved([.folder(folder)], to: SidebarPlace(section: SidebarSection.ID(machine: folder.machine.remoteName), before: target))
    }
}

extension WorkspaceTab {
    /// What a tab on this Mac shows while it has neither a name nor a terminal title.
    func fallbackLabel(position: Int, isNumbered: Bool) -> String {
        fallbackLabel(position: position, isNumbered: isNumbered, in: .thisMac)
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
    convenience init(hello: WireHello = .current) {
        self.init(hello: hello, isOnThisMac: true)
    }

    /// A client for a session on this Mac, on a connection that is there already.
    convenience init(transport: any WireTransport, hello: WireHello = .current) {
        self.init(transport: transport, hello: hello, isOnThisMac: true)
    }
}
