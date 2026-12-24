//
//  CatalogHandlers.swift
//  Zutto
//

import ZuttoProtocol

/// The handlers of every catalog the window mirrors (`CatalogHandler`): this Mac's,
/// made at once where the app has an agent beside it, and one for each machine in the
/// list, made with a connection to its agent the first time an effect is for it, and
/// dropped when its connection is ended, with the one driver of what is tried again
/// later (`CatalogRetrying`). What they report comes through one closure.
public final class CatalogHandlers {
    public var onAction: (CatalogAction) -> Void = { _ in }

    /// This Mac's handler, or `nil` in an app that has no agent beside it. Such an
    /// app keeps no catalog of this Mac in its state, so nothing is for one; an
    /// effect that were is dropped, a wait (`retryLater`) once it is over, as what
    /// it then brings is.
    let thisMac: CatalogHandler?

    private let build: SessionBuild
    private let remoteTimes: CatalogHandler.Times

    /// What waits to try an agent again.
    let retrying: CatalogRetrying

    private let timing: any RetryTiming

    /// The handler of each machine whose catalog is connected to, by its name.
    private var macs: [String: CatalogHandler] = [:]

    /// - Parameters:
    ///   - agent: The connection to this Mac's agent, or `nil` where there is none.
    ///   - timing: What the retries wait on, and what says this Mac woke.
    public init(
        agent: (any AgentConnecting)?,
        build: SessionBuild,
        timing: any RetryTiming,
        times: CatalogHandler.Times = CatalogHandler.Times(),
        remoteTimes: CatalogHandler.Times = .remoteMachine
    ) {
        thisMac = agent.map { CatalogHandler(agent: $0, build: build, times: times, timing: timing) }
        retrying = CatalogRetrying(timing: timing)
        self.timing = timing
        self.build = build
        self.remoteTimes = remoteTimes

        // A handler's task may outlive the store's: what it reports then goes nowhere.
        thisMac?.onAction = { [weak self] action in
            self?.onAction(action)
        }

        retrying.onAction = { [weak self] action in
            self?.onAction(action)
        }

        timing.onWake = { [weak self] in
            self?.woke()
        }
    }

    /// This Mac woke from sleep: every Mac's agent is tried at once, one waited for
    /// as one that is being tried, and one that looks connected is asked at once
    /// whether it still is. This Mac's agent is on this Mac.
    private func woke() {
        for name in macs.keys.sorted() {
            let machine = CatalogMachine.machine(name)

            retrying.cancel(machine)
            macs[name]?.wake()
            onAction(.woke(machine))
        }
    }

    /// Carries out an effect for its machine's catalog.
    ///
    /// - Parameter agent: Makes the connection to the agent of the machine in the list
    ///   the effect is for, as the list has it now, or returns `nil` for a machine the
    ///   list does not have: no connection is made to it. It is asked only when the
    ///   machine has no handler yet and the effect needs one, and never for this Mac.
    public func execute(_ effect: CatalogEffect, agent: () -> (any AgentConnecting)?) {
        switch effect {
        case .retryLater(let machine, let wait):
            retrying.retry(machine, after: wait)

            return

        // A machine connected to, or no more, is waited for no more.
        case .disconnect(let machine), .connect(let machine):
            retrying.cancel(machine)

        case .send:
            break
        }

        guard case .machine(let name) = effect.machine else {
            thisMac?.execute(effect)

            return
        }

        if case .disconnect = effect {
            macs.removeValue(forKey: name)?.stop()

            return
        }

        handler(of: name, agent: agent)?.execute(effect)
    }

    /// Whether a machine's catalog has a handler: it was connected to and not ended.
    func isKept(_ name: String) -> Bool {
        macs[name] != nil
    }

    private func handler(of name: String, agent: () -> (any AgentConnecting)?) -> CatalogHandler? {
        if let known = macs[name] {
            return known
        }

        guard let agent = agent() else {
            return nil
        }

        let handler = CatalogHandler(agent: agent, build: build, times: remoteTimes, timing: timing, machine: .machine(name))

        handler.onAction = { [weak self] action in
            self?.onAction(action)
        }

        macs[name] = handler

        return handler
    }
}
