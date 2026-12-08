//
//  SSHCommandLine.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Every argument list `ssh` is started with for a machine, made in one place. This is
/// what reads a `RemoteDestination`'s text for `ssh`: a destination passed the check
/// that keeps an option out, and it stands behind `--` here, where `ssh` reads no
/// option any more.
///
/// ```
/// common:   -S P -o BatchMode=yes -o ConnectTimeout=10 -o ClearAllForwardings=yes
///           -o RemoteCommand=none -o SessionType=default -o StdinNull=no
///           -o ForkAfterAuthentication=no -T -a -x -e none
/// open:     common -o ControlMaster=auto -o ControlPersist=600 -- <destination> true
/// start:    common -o ControlMaster=no -- <destination> hangar-session start <name>
/// connect:  common -o ControlMaster=no -- <destination> hangar-session connect <name>
/// end:      common -o ControlMaster=no -- <destination> hangar-session end <name>
/// close:    -S P -O exit -- <destination>
/// check:    -S P -O check -- <destination>
///
/// For a Mac (`"kind": "mac"`), whose agent's link is L, "$HOME/Library/Application
/// Support/Hangar[.debug]/bin/hangar-session" as the machine's shell reads it:
/// open:     common -o ServerAliveInterval=15 -o ServerAliveCountMax=3
///           -o ControlMaster=auto -o ControlPersist=600 -- <destination> true
/// agent:    common -o ServerAliveInterval=15 -o ServerAliveCountMax=3
///           -o ControlMaster=no -- <destination> L connect
/// attach:   common -o ServerAliveInterval=15 -o ServerAliveCountMax=3
///           -o ControlMaster=no -- <destination> L attach '<socket>'
/// ```
///
/// - **One connection per machine.** Only `open` makes it (`ControlMaster=auto`), and
///   it stays for ten minutes after its last use (`ControlPersist`), unless the
///   machine is given up or the app quits, which end it. The others ride it, and fall
///   back to a connection of their own when it is not there.
/// - **Nothing is ever asked** of the person by these (`BatchMode=yes`): a password,
///   a passphrase or a new host key makes `ssh` fail, and the person answers it in
///   a terminal, with the line `login` gives.
/// - **Nothing of the person's setup that would get in the way:** no command of
///   theirs in place of ours (`RemoteCommand=none`), a session that runs a command
///   and reads its input in the foreground, whatever their config says for a tunnel
///   (`SessionType`, `StdinNull`, `ForkAfterAuthentication`), no forwardings bound a
///   second time, no agent or X11 forwarded, no terminal, and no escape character,
///   which would be read out of the protocol's bytes.
/// - **Host keys** are checked as the person has `ssh` check them: nothing here
///   touches that.
///
/// - **A Mac's connections are kept alive** (`ServerAliveInterval`): its agent's
///   connection lasts as long as the window, and a network that went is found out
///   within a minute. Linux machines keep what they had.
///
/// What runs on the machine is `hangar-session`, by name, with a session's name. `ssh`
/// hands those words to the machine's shell as one line. A session's name is letters,
/// digits and dashes (`SessionID.remoteName`), so nothing in that line needs quoting.
/// On a Mac it is the agent's link of this build kind, in double quotes, so that the
/// shell puts the home folder in and keeps the space, and a socket in single quotes.
nonisolated struct SSHCommandLine: Equatable, Sendable {
    /// Where the socket of the shared connection is.
    let controlPath: SSHControlPath

    /// Where `ssh` connects.
    let destination: RemoteDestination

    /// Whether the machine is a Mac, whose connections are kept alive.
    let keepsAlive: Bool

    /// The program that is run on the machine, found there on the `PATH` a command
    /// run through `ssh` sees. Hangar installs nothing.
    static let tool = "hangar-session"

    /// How many seconds `ssh` has to reach the machine.
    static let connectTimeout = 10

    /// How many seconds the shared connection stays after its last use.
    static let persistence = 600

    /// - Parameter machine: The machine the commands are for.
    init(for machine: RemoteMachine) {
        self.init(controlPath: SSHControlPath(for: machine), destination: machine.destination, keepsAlive: machine.isMac)
    }

    init(controlPath: SSHControlPath, destination: RemoteDestination, keepsAlive: Bool = false) {
        self.controlPath = controlPath
        self.destination = destination
        self.keepsAlive = keepsAlive
    }

    /// How many seconds a Mac's connection may be silent before `ssh` asks whether
    /// the machine is there, and how many questions may go unanswered.
    static let aliveInterval = 15
    static let aliveCountMax = 3

    /// What keeps a Mac's connection alive, and nothing for Linux.
    private var alive: [String] {
        guard keepsAlive else {
            return []
        }

        return ["-o", "ServerAliveInterval=\(Self.aliveInterval)", "-o", "ServerAliveCountMax=\(Self.aliveCountMax)"]
    }

    /// The agent's link on a Mac, for the machine's shell: in Application Support of
    /// the build kind that asks, so that a debug build reaches the debug agent.
    static func agentLink(of build: SessionBuild) -> String {
        "\"$HOME/Library/Application Support/\(build.supportFolder)/bin/\(DaemonProgram.linkName)\""
    }

    /// What every command that may not ask the person anything starts with.
    private var common: [String] {
        [
            "-S", controlPath.argument,
            "-o", "BatchMode=yes",
            "-o", "ConnectTimeout=\(Self.connectTimeout)",
            "-o", "ClearAllForwardings=yes",
        ] + Self.ordinarySession + [
            "-T", "-a", "-x",
            "-e", "none",
        ]
    }

    /// What makes `ssh` run the command it is given and nothing else, with its input
    /// read and itself in the foreground: options a person's config may set
    /// otherwise for a host, and which the command line does not undo by itself.
    private static let ordinarySession = [
        "-o", "RemoteCommand=none",
        "-o", "SessionType=default",
        "-o", "StdinNull=no",
        "-o", "ForkAfterAuthentication=no",
    ]

    /// Makes the shared connection, or finds it there, and runs nothing but `true`.
    var open: [String] {
        common + alive + ["-o", "ControlMaster=auto", "-o", "ControlPersist=\(Self.persistence)", "--", destination.text, "true"]
    }

    /// Ends the shared connection, and with it every command that rides it.
    var close: [String] {
        ["-S", controlPath.argument, "-O", "exit", "--", destination.text]
    }

    /// Asks whether the shared connection is there, of its socket on this Mac alone:
    /// nothing is sent to the machine. `ssh` exits with success when it is.
    var check: [String] {
        ["-S", controlPath.argument, "-O", "check", "--", destination.text]
    }

    func start(_ session: SessionID) -> [String] {
        running("start", session)
    }

    func connect(_ session: SessionID) -> [String] {
        running("connect", session)
    }

    func end(_ session: SessionID) -> [String] {
        running("end", session)
    }

    private func running(_ command: String, _ session: SessionID) -> [String] {
        common + ["-o", "ControlMaster=no", "--", destination.text, Self.tool, command, session.remoteName]
    }

    /// Carries the catalog's protocol to a Mac's agent, through its link.
    func connectAgent(of build: SessionBuild) -> [String] {
        common + alive + ["-o", "ControlMaster=no", "--", destination.text, Self.agentLink(of: build), DaemonProgram.connectWord]
    }

    /// Carries the session protocol to a holder on a Mac, by its socket as the
    /// machine's catalog has it, through the agent's link.
    func attach(_ socket: String, of build: SessionBuild) -> [String] {
        common + alive + ["-o", "ControlMaster=no", "--", destination.text, Self.agentLink(of: build), DaemonProgram.attachWord, socket.shellQuoted]
    }

    /// The line a person enters in a terminal to log in to the machine: `ssh` may
    /// ask them there for a password, a passphrase or about the machine's key, and
    /// leaves the shared connection behind for the tabs.
    ///
    /// It is typed into a shell, which no other line here is: the path and the
    /// destination are quoted for it.
    var login: String {
        let words = [
            "/usr/bin/ssh",
            "-S", controlPath.argument.shellQuoted,
            "-o", "ControlMaster=auto",
            "-o", "ControlPersist=\(Self.persistence)",
            "-o", "ClearAllForwardings=yes",
        ] + Self.ordinarySession + [
            "-a", "-x",
            "--", destination.text.shellQuoted,
            "true",
        ]

        return words.joined(separator: " ")
    }
}
