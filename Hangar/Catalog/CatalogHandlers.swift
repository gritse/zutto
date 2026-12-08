//
//  CatalogHandlers.swift
//  Hangar
//

import HangarRelay

/// The handlers of every catalog the window mirrors (`CatalogHandler`): this Mac's,
/// made at once, and one for each Mac in the list, made with a connection to its
/// agent the first time an effect is for it, and dropped when its connection is
/// ended, with the one driver of what is tried again later (`CatalogRetrying`). What
/// they report comes through one closure.
final class CatalogHandlers {
    var onAction: (CatalogAction) -> Void = { _ in }

    /// This Mac's handler.
    let thisMac: CatalogHandler

    /// Makes the connection to a Mac's agent, through `ssh`.
    private let remoteAgent: (RemoteMachine) -> any AgentConnecting

    private let build: SessionBuild
    private let remoteTimes: CatalogHandler.Times

    /// What waits to try an agent or a tab again.
    let retrying: CatalogRetrying

    /// The handler of each Mac whose catalog is connected to, by its name.
    private var macs: [RemoteMachine.ID: CatalogHandler] = [:]

    /// - Parameters:
    ///   - agent: The connection to this Mac's agent.
    ///   - remoteAgent: Makes the connection to a Mac's agent.
    ///   - timing: What the retries wait on, and what says this Mac woke.
    init(
        agent: any AgentConnecting,
        remoteAgent: @escaping (RemoteMachine) -> any AgentConnecting,
        build: SessionBuild,
        timing: any RetryTiming,
        times: CatalogHandler.Times = CatalogHandler.Times(),
        remoteTimes: CatalogHandler.Times = .remoteMac
    ) {
        thisMac = CatalogHandler(agent: agent, build: build, times: times)
        retrying = CatalogRetrying(timing: timing)
        self.remoteAgent = remoteAgent
        self.build = build
        self.remoteTimes = remoteTimes

        // A handler's task may outlive the store's: what it reports then goes nowhere.
        thisMac.onAction = { [weak self] action in
            self?.onAction(action)
        }

        retrying.onAction = { [weak self] action in
            self?.onAction(action)
        }
    }

    /// Carries out an effect for its machine's catalog.
    ///
    /// - Parameter machine: The Mac in the list the effect is for, as the list has
    ///   it now, or `nil` for this Mac and for a Mac the list does not have: no
    ///   connection is made to it.
    func execute(_ effect: CatalogEffect, machine: RemoteMachine?) {
        switch effect {
        case .retryLater(let machine, let wait):
            retrying.retry(machine, after: wait)

            return

        case .disconnect(let machine):
            retrying.cancel(machine)

        case .connect, .send:
            break
        }

        guard case .mac(let name) = effect.machine else {
            thisMac.execute(effect)

            return
        }

        if case .disconnect = effect {
            macs.removeValue(forKey: name)?.stop()

            return
        }

        handler(of: name, listed: machine)?.execute(effect)
    }

    /// Whether a Mac's catalog has a handler: it was connected to and not ended.
    func isKept(_ name: RemoteMachine.ID) -> Bool {
        macs[name] != nil
    }

    /// Attaches a tab again a moment from now.
    func reattachLater(_ tab: WorkspaceTab.ID) {
        retrying.reattachLater(tab, after: thisMac.times.reattach)
    }

    private func handler(of name: RemoteMachine.ID, listed: RemoteMachine?) -> CatalogHandler? {
        if let known = macs[name] {
            return known
        }

        guard let listed, listed.isMac, listed.id == name else {
            return nil
        }

        let handler = CatalogHandler(agent: remoteAgent(listed), build: build, times: remoteTimes, machine: .mac(name))

        handler.onAction = { [weak self] action in
            self?.onAction(action)
        }

        macs[name] = handler

        return handler
    }
}
