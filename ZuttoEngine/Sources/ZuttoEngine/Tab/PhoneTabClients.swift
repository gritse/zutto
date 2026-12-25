//
//  PhoneTabClients.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

/// Makes each attach's client for real: the shared library's (`SessionClient`), which
/// runs the agent's `attach` on the machine's connection and speaks the session
/// protocol to the tab's holder through it. Each has a way to the machine of its own
/// (`TabAsker`), which is asked how its program ended when the attach was closed.
final class PhoneTabClients: TabClientMaking {
    private let connections: PhoneConnections
    private let build: SessionBuild
    private let hello: Duration

    /// The way of each attach that is not forgotten yet.
    private var askers: [Int: TabAsker] = [:]

    /// - Parameters:
    ///   - connections: The owner of the machines' connections.
    ///   - build: The build kind whose agents are reached.
    ///   - hello: How long a session has to say `hello`.
    init(connections: PhoneConnections, build: SessionBuild, hello: Duration) {
        self.connections = connections
        self.build = build
        self.hello = hello
    }

    func client(for attach: TabAttach) -> any ShellRelaying {
        // The machine went in this very pass: the client says that it was not reached.
        guard let asker = connections.asker(for: attach.tab.machine).map(TabAsker.init) else {
            let client = SessionClient(hello: WireHello.current.naming(zutto: attach.zutto, keepingOthers: true), isOnThisMac: false)

            client.lose(.couldNotReach(.hostNotReached(reason: "gone")))

            return client
        }

        askers[attach.number] = asker

        // The session is named by its id in the log, which is no secret: a path, a
        // title or a host never is.
        return SessionClient.attached(
            to: attach.socket,
            named: attach.tab.session,
            on: RemoteMachineKind(attach.system),
            through: asker,
            of: build,
            zutto: attach.zutto,
            takingBack: attach.takingBack,
            helloTimeout: hello
        )
    }

    func endedInOrder(attach: Int, within time: Duration) async -> Bool {
        guard let program = askers[attach]?.program else {
            return false
        }

        // After a close here the machine says the program's status, or nothing in
        // time. `done` is the ordinary end: of a program that read to the end of
        // what it was sent, and of one whose session ended first.
        let how = await program.ending(within: time).how

        // A machine that said nothing may not have been reached by what was typed,
        // which is still on its way then: its link has to prove itself at once,
        // and is given up if it does not, so that nothing of it arrives later.
        if case .exited = how {} else {
            askers[attach]?.doubt()
        }

        return how == .exited(SessionExitStatus.done)
    }

    func forget(attach: Int) {
        askers[attach] = nil
    }
}

/// One attach's way to its machine: the machine's asker, which remembers the program
/// it ran for the attach.
final class TabAsker: MachineConnection {
    private let asker: PhoneAsker

    /// The program that carries the attach's connection, once it runs.
    private(set) var program: (any MachineProgram)?

    init(_ asker: PhoneAsker) {
        self.asker = asker
    }

    func whenOpen() async -> SessionLaunchError? {
        await asker.whenOpen()
    }

    func run(_ command: AgentCommand) async throws(SessionLaunchError) -> any MachineProgram {
        let program = try await asker.run(command)

        self.program = program

        return program
    }

    func doubt() {
        asker.doubt()
    }
}
