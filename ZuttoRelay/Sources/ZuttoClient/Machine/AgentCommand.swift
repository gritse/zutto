//
//  AgentCommand.swift
//  Zutto
//

import ZuttoProtocol

/// The words that run a machine's agent there, of the build kind that asks, as the
/// machine's shell reads them: on a Mac its agent's link, on Linux `zutto-session`,
/// of the agent's kind for a Debug Zutto (`AgentKind`). They say nothing of how the
/// machine is reached: `ssh` takes them as its last arguments
/// (`SSHCommandLine.agent`), and hands the machine's shell one line of them.
public nonisolated struct AgentCommand: Equatable, Sendable {
    /// The words, each quoted for the machine's shell where it needs it: on a Mac
    /// the link and each word of the agent's, on Linux one word, a line for `sh`.
    public let words: [String]

    /// The words as the one line the machine's shell is handed, which is what `ssh`
    /// makes of its last arguments: for whoever reaches the machine without `ssh`, as
    /// an app that speaks SSH through a library, which is handed one line to run. The
    /// words are quoted for that shell already, so the line is sent as it is.
    public var line: String {
        words.joined(separator: " ")
    }

    /// Carries the catalog's protocol to the machine's agent.
    static func connect(on kind: RemoteMachineKind, of build: SessionBuild) -> AgentCommand {
        AgentCommand([DaemonProgram.connectWord], on: kind, of: build)
    }

    /// Carries the session protocol to a holder on the machine, by its socket as the
    /// machine's catalog has it, through the agent's program.
    static func attach(_ socket: String, on kind: RemoteMachineKind, of build: SessionBuild) -> AgentCommand {
        AgentCommand([DaemonProgram.attachWord, socket.shellQuoted], on: kind, of: build)
    }

    /// The machine's agent run with these words, as its kind has it run.
    private init(_ words: [String], on kind: RemoteMachineKind, of build: SessionBuild) {
        self.words = switch kind {
        case .mac: [Self.agentLink(of: build)] + words
        case .linux: [Self.linuxLine(words, of: build)]
        }
    }

    /// The program that is run on a Linux machine, found there on the `PATH` a
    /// command run through `ssh` sees, or in `~/.local/bin`. Zutto installs nothing.
    static let program = "zutto-session"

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
            "p=$(command -v \(program)) || { echo \"sh: \(program): not found\" >&2; exit \(RemoteStatus.notFound); }",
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
        "[ -s \"$p\" ] || { echo \"\(program): $p is empty\" >&2; exit \(RemoteStatus.notRunnable); }",
        "case $(uname -m) in x86_64|amd64) m=3e;; aarch64|arm64) m=b7;; *) m=??;; esac",
        "case $(od -An -tx1 -N20 \"$p\" 2>/dev/null | tr -d \" \\n\") in \"\"|2321*|7f454c46\(String(repeating: "?", count: 28))$m*) ;;"
            + " *) echo \"\(program): $p is not a program this machine can run: a build for another processor, a file still compressed,"
            + " or a script without #!\" >&2; exit \(RemoteStatus.notRunnable);; esac",
    ].joined(separator: "; ")
}
