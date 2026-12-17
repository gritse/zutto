//
//  SSHCommandLine+Agent.swift
//  Zutto
//

import ZuttoRelay

// The argument lists that reach a machine's agent, of the build kind that asks: on a
// Mac its agent's link, on Linux `zutto-session`, of the agent's kind for a Debug
// Zutto (`AgentKind`); and the machine's connections kept alive.

nonisolated extension SSHCommandLine {
    /// How many seconds a machine's connection may be silent before `ssh` asks
    /// whether the machine is there, and how many questions may go unanswered.
    static let aliveInterval = 15
    static let aliveCountMax = 3

    /// What keeps a machine's connection alive: its agent's connection lasts as long
    /// as the window, and a network that went is found out within a minute.
    var alive: [String] {
        ["-o", "ServerAliveInterval=\(Self.aliveInterval)", "-o", "ServerAliveCountMax=\(Self.aliveCountMax)"]
    }

    /// The agent's link on a Mac, for the machine's shell: in Application Support of
    /// the build kind that asks, so that a debug build reaches the debug agent.
    static func agentLink(of build: SessionBuild) -> String {
        "\"$HOME/Library/Application Support/\(build.supportFolder)/bin/\(DaemonProgram.linkName)\""
    }

    /// The folder a Linux machine's `zutto-session` is also looked for in, after the
    /// `PATH` a command run through `ssh` sees, which may leave it out, as Alpine's
    /// does: where a person installs a program of their own.
    static let usualProgramFolder = "$HOME/.local/bin"

    /// The line that runs `zutto-session` with these words on a Linux machine,
    /// whatever the account's login shell: `sh` is handed it, so that a shell whose
    /// words differ (fish) reads nothing but one quoted word. It looks on the `PATH`
    /// first and then in `~/.local/bin`, and says which agent's kind it is for, also
    /// the person's own, as an empty kind, so that none is taken from the login's
    /// environment.
    ///
    /// A program is run only once its first bytes say that the system can run it
    /// (`runnableCheck`): one the system cannot run, as one built for another kind of
    /// processor, `env` and `sh` would read as a script, line by line. A program not
    /// found makes `sh` end with 127, as it would on the `PATH`, and one that cannot
    /// be run with 126 (`RemoteStatus.cannotRunTheProgram`).
    static func linuxLine(_ words: [String], of build: SessionBuild) -> String {
        let script = [
            "export PATH=\"$PATH:\(usualProgramFolder)\"",
            "p=$(command -v \(tool)) || { echo \"sh: \(tool): not found\" >&2; exit \(RemoteStatus.notFound); }",
            runnableCheck,
            "exec env \(AgentKind.variable)=\(build.agentKind.name ?? "") \"$p\" " + words.joined(separator: " "),
        ]

        return "sh -c " + script.joined(separator: "; ").shellQuoted
    }

    /// What checks that the system can run the program found, `$p`, before it is
    /// run, or ends with 126 saying why: an empty file, which `sh` would run as an
    /// empty script that ends with 0, never is; a script, which names its
    /// interpreter (`#!`), or a program in the system's format (ELF) for this
    /// machine's kind of processor (`e_machine`, its 19th byte: x86-64 or ARM64), or
    /// for any kind on a machine of another, is. A file that cannot be read is left
    /// to the system, as is every file where `od` is missing.
    static let runnableCheck = [
        "[ -s \"$p\" ] || { echo \"\(tool): $p is empty\" >&2; exit \(RemoteStatus.notRunnable); }",
        "case $(uname -m) in x86_64|amd64) m=3e;; aarch64|arm64) m=b7;; *) m=??;; esac",
        "case $(od -An -tx1 -N20 \"$p\" 2>/dev/null | tr -d \" \\n\") in \"\"|2321*|7f454c46\(String(repeating: "?", count: 28))$m*) ;;"
            + " *) echo \"\(tool): $p is not a program this machine can run: a build for another processor, a file still compressed,"
            + " or a script without #!\" >&2; exit \(RemoteStatus.notRunnable);; esac",
    ].joined(separator: "; ")

    /// The machine's agent run with these words, as `ssh` hands the machine's shell
    /// its words.
    private func agent(_ words: [String], of build: SessionBuild) -> [String] {
        switch kind {
        case .mac: [Self.agentLink(of: build)] + words
        case .linux: [Self.linuxLine(words, of: build)]
        }
    }

    /// Carries the catalog's protocol to the machine's agent.
    func connectAgent(of build: SessionBuild) -> [String] {
        common + alive + ["-o", "ControlMaster=no", "--", destination.text] + agent([DaemonProgram.connectWord], of: build)
    }

    /// Carries the session protocol to a holder on the machine, by its socket as the
    /// machine's catalog has it, through the agent's program.
    func attach(_ socket: String, of build: SessionBuild) -> [String] {
        common + alive + ["-o", "ControlMaster=no", "--", destination.text] + agent([DaemonProgram.attachWord, socket.shellQuoted], of: build)
    }
}

nonisolated extension SessionBuild {
    /// The kind of a Linux machine's agent this build kind reaches: a Debug Zutto's
    /// is its own, so that trying a build never touches the person's catalog there.
    var agentKind: AgentKind {
        switch self {
        case .release: .usual
        case .debug: .debug
        case .tests: AgentKind(name: "tests") ?? .debug
        }
    }
}
