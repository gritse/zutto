//
//  CloseConfirmation+Text.swift
//  Hangar
//

import Foundation

// The words of the question, the same wherever it is shown.

nonisolated extension CloseConfirmation {
    /// The question itself.
    var title: String {
        switch target {
        case .tab: String(localized: "Close This Tab?")
        case .workspace: String(localized: "Close This Workspace?")
        case .app: String(localized: "Quit Hangar?")
        }
    }

    /// What saying yes would end.
    var message: String {
        let processes = processNames.formatted(.list(type: .and))

        return switch target {
        case .tab: String(localized: "Closing this tab will end what is running in it: \(processes).")
        case .workspace: String(localized: "Closing this workspace will end what is running in it: \(processes).")
        case .app: String(localized: "Quitting will end what is running: \(processes).")
        }
    }

    /// What the button that says yes reads.
    var confirmTitle: String {
        switch target {
        case .tab, .workspace: String(localized: "Close")
        case .app: String(localized: "Quit")
        }
    }
}
