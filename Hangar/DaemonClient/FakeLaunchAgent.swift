//
//  FakeLaunchAgent.swift
//  Hangar
//

/// A launch agent that exists in memory only: it has the status a test gives it, and
/// records what it was asked.
final class FakeLaunchAgent: LaunchAgentManaging {
    enum Call: Equatable {
        case register
        case unregister
        case kickstart
        case openLoginItemsSettings
    }

    private(set) var calls: [Call] = []

    var status: LaunchAgentStatus

    /// What the status is once the agent was registered, when that works.
    var statusAfterRegistering = LaunchAgentStatus.enabled

    var registerError: LaunchAgentError?
    var unregisterError: LaunchAgentError?
    var kickstartError: LaunchAgentError?

    /// Called when the agent was registered or started again, as the daemon starts
    /// then: a test has its fake daemon answer from here on.
    var whenStarted: (() -> Void)?

    init(status: LaunchAgentStatus = .notRegistered) {
        self.status = status
    }

    func register() throws(LaunchAgentError) {
        calls.append(.register)

        // The system has it already: its status says so from here on.
        if registerError == .alreadyRegistered {
            status = statusAfterRegistering
        }

        if let registerError {
            throw registerError
        }

        status = statusAfterRegistering
        whenStarted?()
    }

    func unregister() async throws(LaunchAgentError) {
        calls.append(.unregister)

        if let unregisterError {
            throw unregisterError
        }

        status = .notRegistered
    }

    func kickstart() async throws(LaunchAgentError) {
        calls.append(.kickstart)

        if let kickstartError {
            throw kickstartError
        }

        whenStarted?()
    }

    func openLoginItemsSettings() {
        calls.append(.openLoginItemsSettings)
    }
}
