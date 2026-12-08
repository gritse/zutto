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
    ///   - place: Where the tab's shell is (`Workspace.labelPlace`).
    func fallbackLabel(position: Int, isNumbered: Bool, in place: TabLabelPlace) -> String {
        isNumbered ? position.formatted() : directoryLabel(in: place)
    }

    /// The directory the tab's shell is in, as the tab is called after it where it is:
    /// on this Mac with the home directory as `~` (`directoryLabel`); on another Mac
    /// as its agent says it, whole, as that Mac's home directory is not known here,
    /// and its machine's name until the agent said it, never a path of this Mac's;
    /// and on a machine outside any catalog that machine's name, as where a shell is
    /// there is not known here (#18).
    func directoryLabel(in place: TabLabelPlace) -> String {
        switch place {
        case .thisMac: directoryLabel
        case .catalogMac(let machine): directory ?? machine
        case .machine(let machine): machine
        }
    }

    /// The name of the directory the tab's shell is in, as `directoryLabel(in:)` says
    /// where it is.
    func directoryName(in place: TabLabelPlace) -> String {
        switch place {
        case .thisMac: directoryName
        case .catalogMac(let machine): directory.map { ($0 as NSString).lastPathComponent } ?? machine
        case .machine(let machine): machine
        }
    }

    /// Whether what the tab is called without a name or a title can be a path, which is
    /// told apart by its end.
    func showsPath(in place: TabLabelPlace) -> Bool {
        switch place {
        case .thisMac: true
        case .catalogMac: directory != nil
        case .machine: false
        }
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
