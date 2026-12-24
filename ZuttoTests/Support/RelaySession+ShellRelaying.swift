//
//  RelaySession+ShellRelaying.swift
//  ZuttoTests
//

@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay

// The session side can be called by the window as it is, without the session protocol
// in between. No tab does: each speaks the protocol to its session through
// `SessionClient`, and it is the session's server that calls `RelaySession`. This is
// kept for tests, which hand a relayed shell the session side itself.
//
// The protocol is the window's view of that side, so it is declared on this side, and
// the session side itself knows nothing of it.

extension RelaySession: ShellRelaying {
    /// The session side itself is never lost to whoever calls it.
    public var loss: SessionLoss? {
        nil
    }

    /// A session side inside this process is on this Mac.
    public var isOnThisMac: Bool {
        true
    }

    /// What the start leaves out is chosen here, as a session's server chooses it.
    public func start(_ start: ShellStart) {
        let shell = HostShell(start, on: .thisOne)

        self.start(executable: shell.executable, environment: shell.environment, name: shell.name, directory: shell.directory)
    }
}
