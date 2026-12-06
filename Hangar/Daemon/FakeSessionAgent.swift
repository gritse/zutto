//
//  FakeSessionAgent.swift
//  Hangar
//

/// A launch agent that exists in memory only: it has the status a test gives it, and
/// records what it was asked.
final class FakeSessionAgent: SessionAgentManaging {
    enum Call: Equatable {
        case register
        case unregister
        case kickstart
        case openLoginItemsSettings
    }

    private(set) var calls: [Call] = []

    var status: SessionAgentStatus

    /// What the status is once the agent was registered, when that works.
    var statusAfterRegistering = SessionAgentStatus.enabled

    var registerError: SessionAgentError?
    var unregisterError: SessionAgentError?
    var kickstartError: SessionAgentError?

    /// Called when the agent was registered or started again, as the daemon starts
    /// then: a test has its fake daemon answer from here on.
    var whenStarted: (() -> Void)?

    init(status: SessionAgentStatus = .notRegistered) {
        self.status = status
    }

    func register() throws(SessionAgentError) {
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

    func unregister() async throws(SessionAgentError) {
        calls.append(.unregister)

        if let unregisterError {
            throw unregisterError
        }

        status = .notRegistered
    }

    func kickstart() async throws(SessionAgentError) {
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
