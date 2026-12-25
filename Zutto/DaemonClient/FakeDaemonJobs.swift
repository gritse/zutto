//
//  FakeDaemonJobs.swift
//  Zutto
//

import ZuttoRelay

/// Copies and launch agents that a test says are there, and a record of what was done
/// to them.
final class FakeDaemonJobs: DaemonJobManaging {
    enum Call: Equatable {
        case install(String)
        case kickstart(String)
        case bootout(String)
        case bootOutRetiredDaemon
        case remove(String)
        case removeUnfinishedCopies
        case removeLoginJobs
    }

    private(set) var calls: [Call] = []

    /// The copy the stable link leads to.
    var linked: ProgramBuild?

    /// The labels of the copies the link was pointed at, in order: apart from
    /// `calls`, whose tests count what is done to the copies.
    private(set) var links: [String] = []

    /// The labels of the copies whose login jobs are where they start at login.
    var loginJobs: Set<String> = []

    /// The labels of the copies whose login jobs were put there, in order: apart from
    /// `calls`, as `links` is.
    private(set) var loginJobsPut: [String] = []

    /// What putting a login job there fails with, if it does.
    var loginJobError: DaemonJobError?

    /// The labels of the launch agents the system has.
    var loaded: Set<String> = []

    /// The copies there are.
    var places: [DaemonPlace] = []

    /// The folders of the copies a process runs from.
    var running: Set<String> = []

    /// The copies' places in `AgentOrder`, by label; one that is not here has no
    /// number.
    var orders: [String: AgentOrder] = [:]

    /// The folders of the copies another app may be installing.
    var fresh: Set<String> = []

    /// What `bootout` fails with, if it does. Without a failure the agent is
    /// unloaded.
    var bootoutError: DaemonJobError?

    /// What `install` fails with, if it does. Without a failure it loads the agent.
    var installError: DaemonJobError?

    /// Whether a successful install leaves the agent loaded.
    var installLoads = true

    /// Called when an agent was installed, kickstarted or installed again: a test
    /// says here what the daemon answers from then on.
    var whenStarted: ((DaemonPlace) -> Void)?

    init(loaded: Set<String> = []) {
        self.loaded = loaded
    }

    func isLoaded(_ place: DaemonPlace) async -> Bool {
        loaded.contains(place.label)
    }

    func install(_ place: DaemonPlace) async throws(DaemonJobError) {
        calls.append(.install(place.label))

        if let installError {
            throw installError
        }

        if installLoads {
            loaded.insert(place.label)
        }

        if !places.contains(place) {
            places.append(place)
        }

        whenStarted?(place)
    }

    func kickstart(_ place: DaemonPlace) async throws(DaemonJobError) {
        calls.append(.kickstart(place.label))
        whenStarted?(place)
    }

    func bootout(_ place: DaemonPlace) async throws(DaemonJobError) {
        calls.append(.bootout(place.label))

        if let bootoutError {
            throw bootoutError
        }

        loaded.remove(place.label)
    }

    /// The labels whose `bootout(label:)` fails.
    var failingBootouts: Set<String> = []

    /// Whether `loadedAgentLabels` says which are loaded.
    var listsLabels = true

    func bootout(label: String) async throws(DaemonJobError) {
        calls.append(.bootout(label))

        if failingBootouts.contains(label) {
            throw .launchctl(reason: "\(label) is still loaded after it was booted out")
        }

        loaded.remove(label)
    }

    /// The agents' labels among those loaded: the ones with `.agent.` in them.
    func loadedAgentLabels() async -> [String]? {
        listsLabels ? loaded.filter { $0.contains(".agent.") }.sorted() : nil
    }

    func bootOutRetiredDaemon() async {
        calls.append(.bootOutRetiredDaemon)
    }

    func copies() -> [DaemonPlace] {
        places
    }

    func isFresh(_ place: DaemonPlace) -> Bool {
        fresh.contains(place.folder)
    }

    func isRunning(from place: DaemonPlace) -> Bool {
        running.contains(place.folder)
    }

    func order(of place: DaemonPlace) -> AgentOrder? {
        orders[place.label]
    }

    func remove(_ place: DaemonPlace) throws(DaemonJobError) {
        calls.append(.remove(place.label))
        places.removeAll { $0 == place }
    }

    func removeLoginJobs() {
        calls.append(.removeLoginJobs)
        loginJobs = []
    }

    func hasLoginJob(_ place: DaemonPlace) -> Bool {
        loginJobs.contains(place.label)
    }

    func putLoginJob(of place: DaemonPlace) throws(DaemonJobError) {
        if let loginJobError {
            throw loginJobError
        }

        loginJobsPut.append(place.label)
        loginJobs.insert(place.label)
    }

    func removeUnfinishedCopies() {
        calls.append(.removeUnfinishedCopies)
    }

    func linkedCopy() -> ProgramBuild? {
        linked
    }

    func link(to place: DaemonPlace) throws(DaemonJobError) {
        links.append(place.label)
        linked = place.agent
    }
}
