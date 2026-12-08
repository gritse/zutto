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
        case .everything: String(localized: "End All Sessions and Quit?")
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
        case .everything(let otherMachines, let leftovers): endingEverything(processes: processes, otherMachines: otherMachines, leftovers: leftovers)
        }
    }

    /// What ending every session of this Mac ends and removes, and what it leaves
    /// running.
    private func endingEverything(processes: String, otherMachines: [String], leftovers: Int) -> String {
        var parts: [String] = []

        switch processNames.count {
        case 0:
            parts.append(String(localized: "No program runs in this Mac's tabs."))

        case 1:
            parts.append(String(localized: "A program runs in one of this Mac's tabs, and ends: \(processes)."))

        default:
            parts.append(String(localized: "Programs run in \(processNames.count) of this Mac's tabs, and end: \(processes)."))
        }

        parts.append(String(localized: "Every session on this Mac ends, this Mac's workspaces and tabs are removed, and Hangar Agent stops and no longer starts at login. The next time you open Hangar, This Mac starts empty."))

        if leftovers > 0 {
            parts.append(String(localized: "Sessions older Hangars left on this Mac run on unless you tick the box below."))
        }

        if !otherMachines.isEmpty {
            let machines = otherMachines.formatted(.list(type: .and))

            parts.append(String(localized: "The sessions on \(machines) are left running."))
        }

        return parts.joined(separator: " ")
    }

    /// The box to tick to also end the sessions older Hangars left on this Mac, or
    /// `nil` when there are none.
    var leftoversChoice: String? {
        guard case .everything(_, let leftovers) = target, leftovers > 0 else {
            return nil
        }

        return leftovers == 1
            ? String(localized: "Also end the session an older Hangar left running")
            : String(localized: "Also end the \(leftovers) sessions older Hangars left running")
    }

    /// Whether a single tab is asked about, by itself or as a set of one, as when "Close
    /// Tabs to the Right" has one tab to close.
    private var isAboutOneTab: Bool {
        switch target {
        case .tab: true
        case .tabs(let tabs, _): tabs.count == 1
        case .workspace, .app, .everything: false
        }
    }

    /// What the button that says yes reads.
    var confirmTitle: String {
        switch target {
        case .tab, .tabs, .workspace: String(localized: "Close")
        case .app: String(localized: "Quit")
        case .everything: String(localized: "End All and Quit")
        }
    }
}
