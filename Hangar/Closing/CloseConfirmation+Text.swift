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
        case .tab, .tabs where isAboutOneTab: String(localized: "Close This Tab?")
        case .tabs: String(localized: "Close These Tabs?")
        case .workspace: String(localized: "Close This Workspace?")
        case .app: String(localized: "Quit Hangar?")
        }
    }

    /// What saying yes would end.
    var message: String {
        let processes = processNames.formatted(.list(type: .and))

        return switch target {
        case .tab, .tabs where isAboutOneTab:
            String(localized: "Closing this tab will end what is running in it: \(processes).")

        case .tabs: String(localized: "Closing these tabs will end what is running in them: \(processes).")
        case .workspace: String(localized: "Closing this workspace will end what is running in it: \(processes).")
        case .app: String(localized: "Quitting will end what is running: \(processes).")
        }
    }

    /// Whether a single tab is asked about, by itself or as a set of one, as when "Close
    /// Tabs to the Right" has one tab to close.
    private var isAboutOneTab: Bool {
        switch target {
        case .tab: true
        case .tabs(let tabs, _): tabs.count == 1
        case .workspace, .app: false
        }
    }

    /// What the button that says yes reads.
    var confirmTitle: String {
        switch target {
        case .tab, .tabs, .workspace: String(localized: "Close")
        case .app: String(localized: "Quit")
        }
    }
}
