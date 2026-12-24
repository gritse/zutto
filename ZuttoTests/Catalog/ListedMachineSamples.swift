//
//  ListedMachineSamples.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A window with this Mac's catalog and a Mac's in the list, the same samples' catalog
/// on both, as a clone of one disk has, for the tests of a Mac in the window.
enum ListedMachineSamples {
    static let work = RemoteMachine.sampleMac()
    static let mac = CatalogMachine.machine("Work")
    static let seed = UUID(uuidString: "22222222-3333-4444-8555-666666666666") ?? UUID()

    /// This Mac's catalog and the Mac's, the same samples' catalog on both, mirrored
    /// and subscribed: this Mac's workspace is 1, the Mac's 2.
    static func both() -> WorkspacesState {
        var state = CatalogWindowSamples.mirrored()

        state.remotes.machines = [work]
        state.catalog.machines[mac] = MachineCatalog(subscription: 1, asked: 1, seed: seed, build: .tests)

        workspacesReduce(state: &state, action: .catalog(.told(mac, .snapshot(CatalogSamples.catalog(revision: 3)))))
        workspacesReduce(state: &state, action: .catalog(.replied(mac, .done(id: 1, revision: 3))))

        return state
    }

    static func macWorkspace(_ state: WorkspacesState) -> Workspace? {
        state.workspaces.first { $0.machine == work.id }
    }

    static func thisMacsWorkspace(_ state: WorkspacesState) -> Workspace? {
        state.workspaces.first { $0.machine == nil }
    }

    static func section(_ state: WorkspacesState) -> SidebarSection? {
        state.sidebarSections.first { $0.id == .machine(work.id) }
    }
}
