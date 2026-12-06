//
//  FakeDaemonJobs.swift
//  Hangar
//

/// Copies and launch agents that a test says are there, and a record of what was done
/// to them.
final class FakeDaemonJobs: DaemonJobManaging {
    enum Call: Equatable {
        case install(String)
        case kickstart(String)
        case bootout(String)
        case remove(String)
    }

    private(set) var calls: [Call] = []

    /// The labels of the launch agents the system has.
    var loaded: Set<String> = []

    /// The copies there are.
    var places: [DaemonPlace] = []

    /// The folders of the copies a process runs from.
    var running: Set<String> = []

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
        loaded.remove(place.label)
    }

    func copies() -> [DaemonPlace] {
        places
    }

    func isRunning(from place: DaemonPlace) -> Bool {
        running.contains(place.folder)
    }

    func remove(_ place: DaemonPlace) throws(DaemonJobError) {
        calls.append(.remove(place.label))
        places.removeAll { $0 == place }
    }
}
