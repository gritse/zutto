//
//  WorkspaceTab+FallbackLabel.swift
//  Hangar
//

import Foundation

nonisolated extension WorkspaceTab {
    /// What the tab shows while it has neither a name nor a terminal title.
    ///
    /// - Parameters:
    ///   - position: Where the tab is in the strip, counted from 1.
    ///   - isNumbered: Whether such tabs show their position. Otherwise they show the
    ///     directory their shell is in.
    ///   - machine: The name of the machine the tab's workspace is on when the tab
    ///     shows it, or `nil` (`Workspace.machineNamingTabs`). A tab on a machine
    ///     outside any catalog shows that name where another shows its directory:
    ///     where its shell is there is not known here (#18), and a path on this Mac
    ///     would be wrong. A catalog's tab on another Mac has its directory from the
    ///     agent there, or from its terminal while it is attached.
    func fallbackLabel(position: Int, isNumbered: Bool, onMachine machine: RemoteMachine.ID?) -> String {
        isNumbered ? position.formatted() : machine ?? directoryLabel
    }

    /// The name of the directory the tab's shell is in, without the path to it: `Tabs`
    /// for `~/MyProjects/hangar/Hangar/Tabs`, and `~` for the home directory.
    var directoryName: String {
        let label = directoryLabel

        return label == "~" ? label : (label as NSString).lastPathComponent
    }

    /// The directory the tab's shell is in, with the home directory written as `~`.
    /// A tab that has not been asked yet is in the home directory, where shells start.
    var directoryLabel: String {
        let directory = directory ?? NSHomeDirectory()

        return (directory as NSString).abbreviatingWithTildeInPath
    }
}
