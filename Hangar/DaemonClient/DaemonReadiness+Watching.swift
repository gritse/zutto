//
//  DaemonReadiness+Watching.swift
//  Hangar
//

// What the window asks of the daemon's readiness: a look at where it stands now. What
// is found is said through `onStanding`.

extension DaemonReadiness: DaemonWatching {
    func prepare() {
        tried = []

        Task {
            await pass(isForASession: true)
        }
    }

    func check() {
        guard !isReady else {
            return
        }

        Task {
            await pass(isForASession: false)
        }
    }
}
