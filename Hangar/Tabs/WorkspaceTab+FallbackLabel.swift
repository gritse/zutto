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
    func fallbackLabel(position: Int, isNumbered: Bool) -> String {
        isNumbered ? position.formatted() : directoryLabel
    }

    /// The directory the tab's shell is in, with the home directory written as `~`.
    /// A tab that has not been asked yet is in the home directory, where shells start.
    private var directoryLabel: String {
        let directory = directory ?? NSHomeDirectory()

        return (directory as NSString).abbreviatingWithTildeInPath
    }
}
