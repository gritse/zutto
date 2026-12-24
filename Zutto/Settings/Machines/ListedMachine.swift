//
//  ListedMachine.swift
//  Zutto
//

import Foundation
import ZuttoClient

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

    /// The dot on its icon.
    nonisolated enum Dot: Equatable, Sendable {
        case connected
        case problem
        case off
    }

    /// The dot, or `nil` while it is being connected to.
    var dot: Dot? {
        guard machine.isEnabled else {
            return .off
        }

        return switch header.status {
        case .ready: .connected
        case .connecting: nil
        case .reconnecting, .agentUnreachable: .problem
        }
    }

    /// What is wrong with it, in short, or `nil`.
    var remark: MachineRemark? {
        guard machine.isEnabled else {
            return nil
        }

        return switch header.status {
        case .ready: header.endsAtLogout == true ? .sessionsEndAtLogout : nil
        case .connecting: nil
        case .reconnecting(let trouble), .agentUnreachable(let trouble): MachineRemark(trouble)
        }
    }

    /// How it stands with its agent, in words: what the dot shows.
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

    /// What VoiceOver says of its icon: what it runs, and how it stands.
    var spokenIcon: String {
        let kind = machine.kind == .mac ? String(localized: "Mac") : String(localized: "Linux")

        return "\(kind), \(standing.lowercased().replacing(" · ", with: ", "))"
    }

    /// Which agent runs there, in words, or `nil` while that is not known.
    private var agent: String? {
        version.map { String(localized: "Agent \($0)") }
    }

    /// How it stands, with its agent while that is known.
    var standingWithAgent: String {
        [standing, agent].compactMap(\.self).joined(separator: " · ")
    }

    /// What its row says after the destination.
    nonisolated enum Aside: Equatable, Sendable {
        /// That it is being connected to, or which agent runs there.
        case words(String)

        case problem(MachineRemark)
    }

    /// What its row says after the destination, or `nil`. There is room for one thing, and a
    /// problem comes before the agent, which the details have too.
    var aside: Aside? {
        if let remark {
            return .problem(remark)
        }

        guard machine.isEnabled else {
            return nil
        }

        return (header.isConnecting ? standing : agent).map(Aside.words)
    }

    /// What the checkbox of its details does.
    var checkboxHelp: String {
        let off = String(localized: "When off, Zutto doesn’t connect to it, and its group leaves the sidebar.")

        return [off, header.sessionsWithoutZutto].compactMap(\.self).joined(separator: " ")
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
