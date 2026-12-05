//
//  HostShell.swift
//  Hangar
//

import Foundation

/// What a session starts its shell with, once everything the window left out has been
/// chosen on the machine the session runs on.
///
/// A window on the session's own machine says all of it, and nothing is chosen. A
/// window on another machine knows neither the person's shell there nor their
/// environment, and says only what its terminal is to a program. The session then
/// starts what a login on that machine would:
///
/// - **The shell** is the one `SHELL` names in the session's own environment, when
///   that is an absolute path to a program that can be run. Otherwise the shell of the
///   account, and otherwise `/bin/sh`. The environment comes first because a program
///   that is linked as this one is on Linux asks only the machine's own list of
///   accounts, and finds no account that a directory service holds.
/// - **Its name** has a dash in front, which makes it a login shell: it reads the
///   person's profile. The session's own environment is the thin one of a command run
///   through `ssh`, with a short `PATH`.
/// - **Its environment** is the session's own, without what is about the session and
///   not the shell: what the program set on itself, what `ssh` said of the connection
///   that started the session, which is gone by the time a later window connects, and
///   where a shell before it was. `SHELL` names the shell that is started, and the
///   account fills in `HOME`, `USER` and `LOGNAME` where they are missing.
/// - **The folder** is the home folder.
///
/// What the window says of its terminal is set over the environment, whichever of the
/// two it is.
///
/// Nothing here starts anything or asks the system anything: the machine is handed
/// in as a value (`HostMachine`), so a test says what the machine is. What this
/// machine is, is read where the session is a process (`HostMachine.thisOne`).
nonisolated struct HostShell: Equatable, Sendable {
    /// The shell's path.
    let executable: String

    /// Its environment, as `NAME=value` entries.
    let environment: [String]

    /// What the shell finds as its own name, in `argv[0]`.
    let name: String

    /// Where it starts.
    let directory: String

    /// The shell that is started when neither the environment nor the account names
    /// one that can be run. Every system has it.
    static let fallbackShell = "/bin/sh"

    /// Variables of the session's own process that are not passed on to its shell.
    ///
    /// - `LIBDISPATCH_LOG` is what `hangar-session` sets on itself on Linux.
    /// - `PWD`, `OLDPWD`, `SHLVL` and `_` are a shell's own notes, of the shell that
    ///   ran `hangar-session start`. The new shell makes its own.
    private static let leftBehind: Set = ["LIBDISPATCH_LOG", "PWD", "OLDPWD", "SHLVL", "_"]

    /// What `ssh` said of the connection that started the session, `SSH_CONNECTION`,
    /// `SSH_CLIENT`, `SSH_TTY` and `SSH_AUTH_SOCK` among it. The session outlives
    /// that connection, and the socket of its agent with it.
    private static let leftBehindPrefix = "SSH_"

    /// Chooses what the start leaves out.
    ///
    /// - Parameters:
    ///   - start: What the window said.
    ///   - machine: The machine the session runs on.
    init(_ start: ShellStart, on machine: HostMachine) {
        let executable = start.executable ?? Self.shell(on: machine)

        self.executable = executable

        name = start.name ?? "-" + Self.lastComponent(of: executable)
        directory = start.directory ?? Self.home(on: machine)

        let chosen = start.environment ?? Self.environment(on: machine, shell: executable)

        environment = Self.setting(start.terminalEnvironment ?? [], over: chosen, sorted: start.environment == nil)
    }

    /// The shell a login on the machine would get.
    private static func shell(on machine: HostMachine) -> String {
        let named = [machine.environment["SHELL"], machine.account?.shell]

        for case let shell? in named where shell.hasPrefix("/") && machine.canRun(shell) {
            return shell
        }

        return fallbackShell
    }

    /// The home folder: where the session's environment says it is, or else where
    /// the account has it, or else the root folder, which every machine has.
    private static func home(on machine: HostMachine) -> String {
        if let home = machine.environment["HOME"], home.hasPrefix("/") {
            return home
        }

        if let home = machine.account?.home, home.hasPrefix("/") {
            return home
        }

        return "/"
    }

    /// The session's own environment as its shell gets it, by name.
    private static func environment(on machine: HostMachine, shell: String) -> [String] {
        var variables = machine.environment.filter { name, _ in
            !leftBehind.contains(name) && !name.hasPrefix(leftBehindPrefix)
        }

        variables["SHELL"] = shell

        if let account = machine.account {
            let fallbacks = ["HOME": account.home, "USER": account.name, "LOGNAME": account.name]

            for (name, value) in fallbacks where variables[name, default: ""].isEmpty {
                variables[name] = value
            }
        }

        return variables.map { "\($0.key)=\($0.value)" }
    }

    /// Sets entries over an environment: an entry takes the place of every one of
    /// its name, and is added when there was none. An entry without a name is left
    /// out.
    ///
    /// - Parameter sorted: Whether the result is sorted by name, as an environment
    ///   that was made here is. One the window said keeps its order.
    private static func setting(_ entries: [String], over environment: [String], sorted: Bool) -> [String] {
        var result = environment

        for entry in entries {
            guard let name = Self.name(of: entry) else {
                continue
            }

            result.removeAll { Self.name(of: $0) == name }
            result.append(entry)
        }

        guard sorted else {
            return result
        }

        return result.sorted { (Self.name(of: $0) ?? $0) < (Self.name(of: $1) ?? $1) }
    }

    /// The name of a `NAME=value` entry, or `nil` when it has none.
    private static func name(of entry: String) -> String? {
        guard let separator = entry.firstIndex(of: "="), separator != entry.startIndex else {
            return nil
        }

        return String(entry[..<separator])
    }

    /// The last part of a path: `bash` for `/bin/bash`.
    private static func lastComponent(of path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }
}
