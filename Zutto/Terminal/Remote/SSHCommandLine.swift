//
//  SSHCommandLine.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// Every argument list `ssh` is started with for a machine, made in one place. This is
/// what reads a `RemoteDestination`'s text for `ssh`: a destination passed the check
/// that keeps an option out, and it stands behind `--` here, where `ssh` reads no
/// option any more.
///
/// ```
/// common:   -S P -o BatchMode=yes -o ConnectTimeout=10 -o ClearAllForwardings=yes
///           -o RemoteCommand=none -o SessionType=default -o StdinNull=no
///           -o ForkAfterAuthentication=no -T -a -x -e none
/// alive:    -o ServerAliveInterval=15 -o ServerAliveCountMax=3
/// open:     common alive -o ControlMaster=auto -o ControlPersist=600 -- <destination> true
/// prove:    common alive -o ControlMaster=no -o ProxyCommand=/usr/bin/false -- <destination> true
/// agent:    common alive -o ControlMaster=no -- <destination> A connect
/// attach:   common alive -o ControlMaster=no -- <destination> A attach '<socket>'
/// close:    -S P -O exit -- <destination>
/// check:    -S P -O check -- <destination>
/// ```
///
/// A is the machine's agent as its kind has it run (`AgentCommand`): on
/// a Mac (`"kind": "mac"`) its link, "$HOME/Library/Application
/// Support/Zutto[.debug]/bin/zutto-session" as the machine's shell reads it; on Linux
/// `zutto-session`, through `sh -c`.
///
/// - **One connection per machine.** Only `open` makes it (`ControlMaster=auto`), and
///   it stays for ten minutes after its last use (`ControlPersist`), unless the
///   machine is given up or the app quits, which end it. The others ride it, and fall
///   back to a connection of their own when it is not there, but for `prove`, which
///   says whether it is, and so may reach the machine no other way.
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
/// - **A machine's connections are kept alive** (`ServerAliveInterval`): its agent's
///   connection lasts as long as the window, and a network that went is found out
///   within a minute.
///
/// `ssh` hands the words behind the destination to the machine's shell as one line.
/// On a Mac the agent's link of this build kind is in double quotes, so that the shell
/// puts the home folder in and keeps the space, and a socket in single quotes.
nonisolated struct SSHCommandLine: Equatable, Sendable {
    /// Where the socket of the shared connection is.
    let controlPath: SSHControlPath

    /// Where `ssh` connects.
    let destination: RemoteDestination

    /// What the machine is, which chooses how its agent is run there.
    let kind: RemoteMachineKind

    /// How many seconds `ssh` has to reach the machine.
    static let connectTimeout = 10

    /// How many seconds the shared connection stays after its last use.
    static let persistence = 600

    /// - Parameter machine: The machine the commands are for.
    init(for machine: RemoteMachine) {
        self.init(controlPath: SSHControlPath(for: machine), destination: machine.destination, kind: machine.kind)
    }

    init(controlPath: SSHControlPath, destination: RemoteDestination, kind: RemoteMachineKind = .linux) {
        self.controlPath = controlPath
        self.destination = destination
        self.kind = kind
    }

    /// What every command that may not ask the person anything starts with.
    var common: [String] {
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

    /// Runs nothing but `true` through the shared connection, and through no other. An
    /// `ssh` that finds no connection to ride, or loses it, makes one of its own, and
    /// would say that all is well: this one is given a program for its way that ends at
    /// once, which only a connection of its own would use.
    var prove: [String] {
        common + alive + ["-o", "ControlMaster=no", "-o", "ProxyCommand=/usr/bin/false", "--", destination.text, "true"]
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

    /// The process that keeps the shared connection, as `ssh` names it when it was asked
    /// whether the connection is there (`check`): "Master running (pid=4711)". `nil` for
    /// anything else.
    static func keeper(in said: String) -> Int32? {
        said.firstMatch(of: /\(pid=(\d+)\)/).flatMap { Int32($0.1) }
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
        ] + alive + Self.ordinarySession + [
            "-a", "-x",
            "--", destination.text.shellQuoted,
            "true",
        ]

        return words.joined(separator: " ")
    }
}
