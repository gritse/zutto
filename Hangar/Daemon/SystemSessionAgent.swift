//
//  SystemSessionAgent.swift
//  Hangar
//

import Foundation
import ServiceManagement

/// The launch agent as the system's service management has it (`SMAppService`).
///
/// The agent is described by a file inside the app
/// (`Contents/Library/LaunchAgents/<label>.plist`), which names the app's own program
/// with `daemon` as what to run. Registering it needs no password and no approval:
/// the system tells the person once that Hangar can run in the background, and lists
/// Hangar under System Settings ▸ General ▸ Login Items & Extensions, where they can
/// turn it off (`docs/server-research.md`, section 12.10).
///
/// Nothing here is called by a launch that hosts the unit tests: that launch is
/// handed a fake, and should it get here all the same, nothing is registered.
final class SystemSessionAgent: SessionAgentManaging {
    /// The agent's label, which is also how `launchctl` names it.
    let label: String

    private let service: SMAppService

    /// How long `launchctl` has to end.
    private static let kickstartTimeout = Duration.seconds(5)

    /// - Parameter label: The agent's label. The file that describes it is in the
    ///   app under that name with `.plist`.
    init(label: String) {
        self.label = label
        service = SMAppService.agent(plistName: label + ".plist")
    }

    var status: SessionAgentStatus {
        SessionAgentStatus(service.status)
    }

    func register() throws(SessionAgentError) {
        try refuseInTests()

        do {
            try service.register()
        } catch {
            throw SessionAgentError(error)
        }
    }

    func unregister() async throws(SessionAgentError) {
        try refuseInTests()

        do {
            try await service.unregister()
        } catch {
            throw SessionAgentError(error)
        }
    }

    func kickstart() async throws(SessionAgentError) {
        try refuseInTests()

        let run: ProcessRun

        do throws(ProcessRunError) {
            run = try await ProcessRunner.result(
                of: "/bin/launchctl",
                arguments: ["kickstart", "-k", "gui/\(getuid())/\(label)"],
                environment: [:],
                timeout: Self.kickstartTimeout
            )
        } catch {
            throw .failed(reason: error.message)
        }

        guard run.status == EXIT_SUCCESS else {
            let said = String(decoding: run.errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)

            throw .failed(reason: "launchctl kickstart ended with status \(run.status): \(said)")
        }
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func refuseInTests() throws(SessionAgentError) {
        guard !ProcessInfo.processInfo.isRunningTests else {
            throw .failed(reason: "a launch that hosts the unit tests registers and starts no agent")
        }
    }
}
