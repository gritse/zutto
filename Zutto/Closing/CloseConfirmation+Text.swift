//
//  CloseConfirmation+Text.swift
//  Zutto
//

import Foundation

// The words of the question, the same wherever it is shown.

nonisolated extension CloseConfirmation {
    /// The question itself.
    var title: String {
        switch target {
        case .tab where isAboutAPane: String(localized: "Close This Pane?")
        case .tab, .tabs where isAboutOneTab: String(localized: "Close This Tab?")
        case .tabs: String(localized: "Close These Tabs?")
        case .workspace: String(localized: "Close This Workspace?")
        case .app: String(localized: "Quit Zutto?")
        case .everything: String(localized: "End All Sessions and Quit?")
        case .renewal: String(localized: "Restart These Sessions?")
        }
    }

    /// What saying yes would end.
    var message: String {
        let processes = processNames.formatted(.list(type: .and))

        return switch target {
        case .tab where isAboutAPane:
            String(localized: "Closing this pane will end what is running in it: \(processes).")

        case .tab, .tabs where isAboutOneTab:
            String(localized: "Closing this tab will end what is running in it: \(processes).")

        case .tabs: String(localized: "Closing these tabs will end what is running in them: \(processes).")
        case .workspace: String(localized: "Closing this workspace will end what is running in it: \(processes).")
        case .app: String(localized: "Quitting will end what is running: \(processes).")
        case .everything(let otherMachines, let leftovers): endingEverything(processes: processes, otherMachines: otherMachines, leftovers: leftovers)
        case .renewal(let tabs, let others, let resumesClaude, let programs):
            renewing(processes: processes, tabs: tabs.count, others: others, resumesClaude: resumesClaude, programs: programs)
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

        parts.append(String(localized: "Every session on this Mac ends, this Mac's workspaces and tabs are removed, and Zutto Agent stops and no longer starts at login. The next time you open Zutto, This Mac starts empty."))

        if leftovers > 0 {
            parts.append(String(localized: "Sessions older Zuttos left on this Mac run on unless you tick the box below."))
        }

        if !otherMachines.isEmpty {
            let machines = otherMachines.formatted(.list(type: .and))

            parts.append(String(localized: "The sessions on \(machines) are left running."))
        }

        return parts.joined(separator: " ")
    }

    /// What starting this Mac's sessions from before an update again ends and loses,
    /// what it brings back, and what it leaves.
    private func renewing(processes: String, tabs: Int, others: Bool, resumesClaude: Bool, programs: [String]) -> String {
        var parts: [String] = []

        if tabs == 1 {
            parts.append(String(localized: "One tab on this Mac still runs on the Zutto Agent from before an update."))
        } else {
            parts.append(String(localized: "\(tabs) tabs on this Mac still run on the Zutto Agent from before an update."))
        }

        switch (processNames.count, tabs) {
        case (0, 1):
            parts.append(String(localized: "No program runs in it."))

        case (0, _):
            parts.append(String(localized: "No program runs in them."))

        case (1, 1):
            parts.append(String(localized: "A program runs in it, and ends: \(processes)."))

        case (1, _):
            parts.append(String(localized: "A program runs in one of them, and ends: \(processes)."))

        default:
            parts.append(String(localized: "Programs run in \(processNames.count) of them, and end: \(processes)."))
        }

        if tabs == 1 {
            parts.append(String(localized: "It gets a new shell in its folder, started by the Zutto Agent that runs now. What is on its screen is lost."))
        } else {
            parts.append(String(localized: "Each gets a new shell in its folder, started by the Zutto Agent that runs now. What is on their screens is lost."))
        }

        if resumesClaude {
            parts.append(String(localized: "Claude Code is brought back in the tabs that ran it; what it was in the middle of is not."))
        } else {
            parts.append(String(localized: "Claude Code is not brought back: tab-restore-claude-code-session is off."))
        }

        // The list, as the window does not know which tab ran one of them.
        if programs.count == 1 {
            parts.append(String(localized: "\(programs[0]) is started again in the tabs that ran it, with the arguments it had."))
        } else if !programs.isEmpty {
            let listed = programs.formatted(.list(type: .and))

            parts.append(String(localized: "\(listed) are started again in the tabs that ran them, with the arguments they had."))
        }

        if others {
            parts.append(String(localized: "This Mac's other tabs are left as they are."))
        }

        return parts.joined(separator: " ")
    }

    /// The box to tick to also end the sessions older Zuttos left on this Mac, or
    /// `nil` when there are none.
    var leftoversChoice: String? {
        guard case .everything(_, let leftovers) = target, leftovers > 0 else {
            return nil
        }

        return leftovers == 1
            ? String(localized: "Also end the session an older Zutto left running")
            : String(localized: "Also end the \(leftovers) sessions older Zuttos left running")
    }

    /// Whether a single tab is asked about, by itself or as a set of one, as when "Close
    /// Tabs to the Right" has one tab to close, or a tab of several panes, which closes
    /// with no tab kept.
    private var isAboutOneTab: Bool {
        switch target {
        case .tab: true
        case .tabs(let tabs, let kept): tabs.count == 1 || kept == nil
        case .workspace, .app, .everything, .renewal: false
        }
    }

    /// What the button that says yes reads.
    var confirmTitle: String {
        switch target {
        case .tab, .tabs, .workspace: String(localized: "Close")
        case .app: String(localized: "Quit")
        case .everything: String(localized: "End All and Quit")
        case .renewal: String(localized: "Restart")
        }
    }
}
