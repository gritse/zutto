//
//  MobileState+Asking.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

// The one doorway through which the phone asks a machine's agent for a change.
// Whatever the person does, a new tab, a name, a move, a close, a session started
// again, ends in `askAgent`, and so does what the engine asks by itself. It asks
// nothing of a machine that takes no changes, which is one function's to say
// (`takesChanges`): the same one a screen's `takesChanges` is written from.
//
// The requests themselves are the shared library's (`MachineCatalog+Asking`,
// `MachineCatalog+Changes`), by the catalog's ids alone. What is asked waits among
// the catalog's pending requests and is laid over what the machine told, so that it
// is in the list before the function that asked returns. The phone tells a machine
// none of its settings: it has none, and what a client tells replaces what the Mac
// told there.

nonisolated extension MobileState {
    /// Whether a change can be asked of a machine now: the app is in front, the
    /// machine is listed, and it is connected, which is its agent followed over a
    /// link that is there (`Standing+Agent.swift`). An agent that is being
    /// connected to, or was left with the app, is not followed, so nothing is asked
    /// of it either.
    func takesChanges(_ machine: Machine.ID) -> Bool {
        guard isThere, machines.record(machine) != nil, let known = catalog?.machines[machine.catalog] else {
            return false
        }

        return Standing(connection: connections.records[machine], catalog: known) == .connected
    }

    /// A machine's list as it is now, which is what the objects say unless the
    /// lists are held: what a change is about is looked up in it, and called what
    /// it calls it. `nil` for a machine that is not listed, and until its agent
    /// ever told its catalog.
    func list(of machine: Machine.ID) -> ListShown? {
        guard let record = machines.record(machine), let known = catalog?.machines[machine.catalog] else {
            return nil
        }

        return ListShown(known, of: machine, called: record.name, directories: directories[machine] ?? [:])
    }

    /// The other panes of the split a tab is in, on its machine as it is now: none
    /// for a tab of its own.
    func panes(besides tab: WorkspaceTab.ID) -> [WorkspaceTab.ID] {
        let panes = catalog?.machines[tab.machine.catalog]?.view?.split(of: tab.session)?.sessions ?? []

        return panes.filter { $0 != tab.session }.map { WorkspaceTab.ID(machine: tab.machine, session: $0) }
    }

    /// Whether a new tab was asked of its machine and is not answered yet: what the
    /// function that asked for it answers by, whatever the lists show by then.
    func isAsked(for tab: WorkspaceTab.ID) -> Bool {
        catalog?.machines[tab.machine.catalog]?.isStarting(tab.session) == true
    }

    /// Why nothing is asked about a thing a machine's list does not have: it is
    /// gone, or the place it was to go to is, unless the machine takes no changes,
    /// whose list may be behind. Of a machine that is not listed any more
    /// everything is gone.
    func whyMissing(on machine: Machine.ID, isPlace: Bool = false) -> FailedChange.Why {
        guard machines.record(machine) != nil else {
            return .gone
        }

        guard takesChanges(machine) else {
            return .notConnected
        }

        return isPlace ? .placeGone : .gone
    }

    /// The doorway: has a machine's catalog make requests, each numbered and
    /// pending, for whoever asked to send in that order.
    ///
    /// - Parameter make: Makes the requests on the machine's catalog, with the
    ///   shared library's functions.
    /// - Returns: The requests, none when there is nothing to ask; `nil` when the
    ///   machine takes no changes, and nothing was made.
    mutating func askAgent(of machine: Machine.ID, _ make: (inout MachineCatalog) -> [CatalogRequest]) -> [CatalogRequest]? {
        guard takesChanges(machine), var known = catalog?.machines[machine.catalog] else {
            return nil
        }

        let requests = make(&known)

        catalog?.machines[machine.catalog] = known

        return requests
    }

    /// Asks a machine's agent for one thing the person did, and keeps which requests
    /// it was made of, so that they fail as one. Of a machine that takes no changes
    /// nothing is asked, and the change failed (`.notConnected`, and `.gone` for a
    /// machine that is not listed any more). What makes no request is so already,
    /// and no failure.
    ///
    /// - Parameters:
    ///   - label: What it is about, as the list calls it.
    ///   - workspace: The workspace asked for with it, by its id in the catalog,
    ///     which is closed again if the change fails and left it without a tab.
    /// - Returns: The effects that send the requests.
    mutating func change(
        _ what: FailedChange.What,
        about label: String?,
        on machine: Machine.ID,
        making workspace: String? = nil,
        _ make: (inout MachineCatalog) -> [CatalogRequest]
    ) -> [MobileEffect] {
        guard let requests = askAgent(of: machine, make) else {
            return fail(what, about: label, on: machine, machines.record(machine) == nil ? .gone : .notConnected)
        }

        guard !requests.isEmpty else {
            return []
        }

        var open: [Int: CatalogRequest] = [:]

        for request in requests {
            if let id = request.id {
                open[id] = request
            }
        }

        changes.asked[machine, default: []].append(AskedChange(what: what, label: label, open: open, madeWorkspace: workspace))

        return requests.map { .catalog(.send(machine.catalog, $0)) }
    }

    /// A change that is not asked, and why.
    mutating func fail(_ what: FailedChange.What, about label: String?, on machine: Machine.ID, _ why: FailedChange.Why) -> [MobileEffect] {
        changes.fail(what, about: label, on: machine, why)

        return []
    }
}
