//
//  PhoneAgents.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

/// Carries out what following the machines' agents asks for: the shared library's
/// handlers (`CatalogHandlers`), one for each machine, each on a channel of its own
/// (`PhoneAgentChannel`) that rides the machine's one connection. What the handlers
/// say comes back as actions.
///
/// It decides nothing but one thing it alone can tell: a handler that says its
/// machine was not reached, when its channel was only told to stand by, is not
/// reported as a trouble (`MobileAction.stoodBy`).
final class PhoneAgents {
    /// Receives what the handlers said.
    var onAction: (MobileAction) -> Void = { _ in }

    private let handlers: CatalogHandlers
    private let connections: PhoneConnections
    private let build: SessionBuild

    /// The channel of each machine that has a handler.
    private var channels: [Machine.ID: PhoneAgentChannel] = [:]

    /// - Parameters:
    ///   - connections: The owner of the machines' connections, which hands each
    ///     channel a way of its own.
    ///   - build: The build kind whose agents are reached.
    ///   - timing: What the handlers' waits go by, and the wait before a next try.
    ///   - times: How a machine's agent is tried, and when it is asked whether its
    ///     connection still is there.
    init(connections: PhoneConnections, build: SessionBuild, timing: any RetryTiming, times: CatalogHandler.Times = .remoteMachine) {
        self.connections = connections
        self.build = build
        handlers = CatalogHandlers(agent: nil, build: build, timing: timing, remoteTimes: times)

        handlers.onAction = { [weak self] action in
            self?.took(action)
        }
    }

    /// Carries out an effect for a machine's agent.
    ///
    /// - Parameter system: What the machine of this id is, as it is listed now, or
    ///   `nil` for one that is not.
    func execute(_ effect: CatalogEffect, system: (Machine.ID) -> MachineSystem?) {
        guard let machine = Machine.ID(effect.machine) else {
            return
        }

        handlers.execute(effect) {
            guard let system = system(machine), let asker = connections.asker(for: machine) else {
                return nil
            }

            let channel = PhoneAgentChannel(
                machine: machine,
                system: system,
                asker: asker,
                build: build,
                hello: connections.services.times.agentHello
            )

            channels[machine] = channel

            return channel
        }

        // The handler went, and its channel with it.
        if case .disconnect = effect {
            channels[machine] = nil
        }
    }

    /// Ends every connection to an agent, as the store goes.
    func stop() {
        for machine in channels.keys {
            handlers.execute(.disconnect(machine.catalog)) { nil }
        }

        channels = [:]
    }

    /// Whether a machine's agent has a channel: it was connected to and not ended.
    func hasChannel(for machine: Machine.ID) -> Bool {
        channels[machine] != nil
    }

    /// Where the channels and the shared library's part of the state differ, each in
    /// a few words; nothing when they agree. For tests.
    func disagreements(with state: CatalogState?) -> [String] {
        channels.keys
            .filter { state?.machines[$0.catalog] == nil }
            .map { "the agent of \($0.rawValue) has a channel, and the state does not follow it" }
            .sorted()
    }

    private func took(_ action: CatalogAction) {
        if case .unreachable(let named, .notReached) = action,
           let machine = Machine.ID(named),
           let standBy = channels[machine]?.takeStandBy() {
            onAction(.stoodBy(machine, standBy))

            return
        }

        onAction(.catalog(action))
    }
}
