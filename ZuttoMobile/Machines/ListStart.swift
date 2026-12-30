//
//  ListStart.swift
//  Zutto
//

import ZuttoEngine

/// How the list of machines begins.
enum ListStart: Equatable {
    /// With the tab that was shown when the app ended, if there was one.
    case lastTab

    /// As a notification that was tapped has it: with its tab, or with the list alone.
    case tab(WorkspaceTab.ID)
    case list
}
