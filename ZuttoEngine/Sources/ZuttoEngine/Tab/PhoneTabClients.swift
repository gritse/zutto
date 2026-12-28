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
    /// How many bytes of a tab's pictures the phone takes after each paint: 2 MiB, less
    /// than the Mac, as each return to a tab attaches anew and has them sent again, also
    /// over a mobile network.
    static let pictureBytes = 2 << 20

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
            pictureBytes: Self.pictureBytes,
            helloTimeout: hello
        )
    }

    func endedInOrder(attach: Int, within time: Duration) async -> Bool {
        await askers[attach]?.endedInOrder(within: time) ?? false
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

    /// Whether the attach's program ended the ordinary way after it was closed, as
    /// `TabClientMaking.endedInOrder` asks it.
    ///
    /// After a close here the machine says the program's status, or nothing in
    /// time. `done` is the ordinary end: of a program that read to the end of what
    /// it was sent, and of one whose session ended first.
    ///
    /// A machine that said nothing may not have been reached by what was typed,
    /// which is still on its way then: its link has to prove itself at once, and is
    /// given up if it does not, so that nothing of it arrives later. That is `false`,
    /// and so is a link the app left meanwhile, at once, as nothing proves it then.
    ///
    /// A link that proved itself answers, so its machine has read what was sent
    /// before the proof and handed it to the program: a machine that stood still
    /// for a moment says the program's end right behind its proof. That word is
    /// waited for once more, as long again, and it alone settles what was typed,
    /// as on a network that works. The proof by itself does not: it says nothing of
    /// a program that has not read what the machine handed it. A program whose
    /// channel ran out of the time a closed one has meanwhile (`SSHLimits.closing`)
    /// says nothing any more.
    func endedInOrder(within time: Duration) async -> Bool {
        guard let program else {
            return false
        }

        var how = await program.ending(within: time).how

        if case .exited = how {} else {
            asker.doubt()

            guard await asker.whenProven() else {
                return false
            }

            how = await program.ending(within: time).how
        }

        return how == .exited(SessionExitStatus.done)
    }
}
