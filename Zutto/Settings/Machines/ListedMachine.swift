//
//  ListedMachine.swift
//  Zutto
//

import Foundation

/// A machine as the Machines pane lists it, in use or switched off.
nonisolated struct ListedMachine: Identifiable, Equatable, Sendable {
    let machine: RemoteMachine

    /// Its header as the sidebar has it: how it stands and what is wrong with it, in the
    /// same words.
    let header: SidebarSection

    /// Which agent runs there (`AgentGreeting.versionText`), while it is connected to.
    var version: String?

    var canMoveUp = false
    var canMoveDown = false

    var id: RemoteMachine.ID { machine.id }

    /// Where it is reached and what it is.
    var place: String {
        switch machine.kind {
        case .mac: String(localized: "\(machine.destination.text) · Mac")
        case .linux: String(localized: "\(machine.destination.text) · Linux")
        }
    }

    /// How it stands with its agent.
    var standing: String {
        guard machine.isEnabled else {
            return String(localized: "Off")
        }

        return switch header.status {
        case .ready: String(localized: "Connected")
        case .connecting: String(localized: "Connecting…")
        case .reconnecting: String(localized: "Not connected · trying again")
        case .agentUnreachable: String(localized: "Not connected")
        }
    }

    var isConnecting: Bool {
        machine.isEnabled && header.isConnecting
    }

    /// What becomes of its sessions without Zutto, or `nil` for one that is off, of which
    /// that is not known.
    var sessionsWithoutZutto: String? {
        machine.isEnabled ? header.sessionsWithoutZutto : nil
    }

    /// What its checkbox does.
    var checkboxHelp: String {
        let off = String(localized: "Off: Zutto does not connect to it, and its group leaves the sidebar.")

        return [off, sessionsWithoutZutto].compactMap(\.self).joined(separator: " ")
    }

    var warning: String? {
        machine.isEnabled ? header.warning : nil
    }

    /// The warning with the release's page, should it name it, as a link.
    var linkedWarning: AttributedString? {
        warning.map { ReleasePage.linked($0) }
    }

    /// Whether it is on and not reached, so that trying it again and logging in to it are
    /// offered.
    var needsConnecting: Bool {
        machine.isEnabled && header.status.isAgentUnreachable
    }
}
