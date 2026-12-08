//
//  SessionSandbox+Launching.swift
//  HangarTests
//

import Foundation
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

// Sessions that a launcher starts in the sandbox, as the app starts them: the launcher
// does not say which process a session is, so the sandbox keeps the session, and
// finds its process through its socket afterwards.
//
// This is apart from the sandbox itself, which the session side's tests use where the
// app is not built.

extension SessionProcessLauncher {
    /// A launcher whose sessions are started by running a tool's `start`, as the
    /// app started them before it had a daemon, and as the tests start
    /// `hangar-session`. Without a tool, the launcher has no program to run.
    convenience init(
        executable: URL?,
        sockets: SessionSockets = SessionSockets(),
        build: SessionBuild,
        helloTimeout: Duration = .seconds(10)
    ) {
        self.init(
            starter: ProgramSessionStarter(program: executable.map { SessionProgram.tool(at: $0.path) }),
            sockets: sockets,
            build: build,
            helloTimeout: helloTimeout
        )
    }
}

extension SessionSandbox {
    /// Where the sockets of sessions are, as the app has it. The tests' build has
    /// its folder there, which is the sandbox's.
    static let places = SessionSockets()

    /// A launcher as the app has one, with the sandbox's tool, whose sessions go
    /// into the tests' folder. What it starts is ended afterwards when the test
    /// starts it through `launch(for:with:)` here, or says so with `note(_:)`.
    func makeLauncher() -> SessionProcessLauncher {
        SessionProcessLauncher(executable: URL(fileURLWithPath: tool), sockets: Self.places, build: .tests)
    }

    /// A launcher as the app has one, whose sessions are started by a daemon of
    /// the sandbox's own (`startDaemon`), in the tests' folder, with nothing to
    /// start one when that daemon cannot.
    func makeLauncher(asking daemon: StartedDaemon) -> SessionProcessLauncher {
        let connection = daemon.connection
        let agent = ProgramBuild(bundle: Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp)
        let place = agent.map { DaemonPlace(build: .tests, agent: $0, agents: Self.folder + "/Agents") }
        let readiness = DaemonReadiness(jobs: FakeDaemonJobs(loaded: Set(place.map { [$0.label] } ?? [])), daemon: connection, agent: FakeAgent(), place: place, agentNumber: 1)

        let starter = DaemonSessionStarter(readiness: readiness, fallback: FakeSessionStarter())

        return SessionProcessLauncher(starter: starter, sockets: Self.places, build: .tests)
    }

    /// Has a launcher start a session for a tab, as the app does, and keeps the
    /// session to be ended afterwards.
    func launch(for tab: WorkspaceTab.ID, with launcher: SessionProcessLauncher) -> LaunchedSession {
        let session = launcher.launch(for: tab)

        note(session.id)

        // A launch that is still under way is ended by the launcher's own way: the
        // session side is let go of, and the launcher then ends the session it was
        // starting. Letting go of one that was let go of already does nothing.
        afterwards.append {
            session.session.close()
        }

        return session
    }

    /// Keeps a session to be ended afterwards, and its socket to be removed. Its
    /// process is found then, through the socket.
    func note(_ session: SessionID) {
        sockets.append(Self.places.path(of: session))
    }

    /// The path of the socket of a session of the tests' own.
    func socket(of session: SessionID) -> String {
        Self.places.path(of: session)
    }
}
