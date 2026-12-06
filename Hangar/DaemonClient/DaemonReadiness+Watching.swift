//
//  DaemonReadiness+Watching.swift
//  Hangar
//

// What the window asks of the daemon's readiness: a look at where it stands now, and
// the place in System Settings that decides it. What is found is said through
// `onStanding`.

extension DaemonReadiness: DaemonWatching {
    func check() {
        isRefusalStale = refusal != nil

        // Asked of the system each time, which costs next to nothing: the person
        // can turn Hangar's background activity off at any moment.
        guard !isReady || agent.status != .enabled else {
            return
        }

        Task {
            await pass(isForASession: false)
        }
    }

    func openSettings() {
        agent.openLoginItemsSettings()
    }
}
