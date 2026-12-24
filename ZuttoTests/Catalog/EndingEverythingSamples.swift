//
//  EndingEverythingSamples.swift
//  ZuttoTests
//

import Foundation
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay

/// Windows on their way through "End All Sessions and Quit", for its tests.
enum EndingEverythingSamples {
    static let left = HolderProcess(pid: 77, socket: "/t/old", started: 1, executable: "/x/Zutto Agent")
    static let target = CloseTarget.everything(otherMachines: ["Work", "Playground"], leftovers: 1)

    /// This Mac's catalog mirrored, and in the list a Mac with a workspace of its own,
    /// a Linux machine and one switched off.
    static func window() -> WorkspacesState {
        var state = CatalogWindowSamples.mirrored()

        state.remotes.machines = [.sampleMac(), .sample(), .sample(name: "Off", destination: "off", isEnabled: false)]
        state.catalog.machines[.machine("Work")] = MachineCatalog()
        state.workspaces.append(Workspace.sample(id: 9, tabs: [1], selected: 1, machine: "Work"))

        return state
    }

    /// The window once the question is up.
    static func asked() -> WorkspacesState {
        var state = window()

        workspacesReduce(state: &state, action: .endEverythingRequested)
        workspacesReduce(state: &state, action: .daemon(.leftoversFound([left])))
        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: target, processNames: ["top"])))

        return state
    }

    /// The window once the person said yes, the request to the agent being 2.
    static func ending(alsoLeftovers: Bool = true) -> WorkspacesState {
        var state = asked()

        workspacesReduce(state: &state, action: .closing(alsoLeftovers ? .confirmedWithLeftovers : .confirmed))

        return state
    }

    /// The window once the agent answered, and what is left is being ended.
    static func endingTheRest() -> WorkspacesState {
        var state = ending()

        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 2, revision: 4))))

        return state
    }
}
