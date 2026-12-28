//
//  HolderShell.swift
//  Zutto
//

import Foundation

/// The shell a holder of Zutto Agent's catalog starts by itself, before it says
/// that it listens, so that a session the catalog says is `running` has a shell that
/// runs, whether a window comes or not. A window's later `start` is ignored, as a
/// second one always is. Handed down on the holder's command line, after its
/// `--ready-fd`: `--shell`, then `--shell-in <directory>`, `--shell-tools <folder>`,
/// `--shell-integration <folder>` and, for tests, `--shell-program <path>`.
///
/// The shell is chosen on the holder's machine as `HostShell` does, with what a Mac
/// needs beside it: the account's shell before a `SHELL` that may be stale, the
/// agent's socket of `ssh-agent` kept when the holder was not started through `ssh`,
/// a language when none is set, and the terminal's variables (`TerminalVariables`).
public nonisolated struct HolderShell: Equatable, Sendable {
    /// The directory the shell starts in, or `nil` for the home folder. One that is
    /// not there, or does not answer in time, is the home folder too.
    public var directory: String?

    /// The program to start in place of the account's shell, for tests.
    public var program: String?

    /// A line the shell is typed once it shows its first prompt, as the command that
    /// resumes a Claude Code session or starts a listed program again
    /// (`ListedProgram`), or `nil`. One line, without control characters.
    public var input: String?

    /// The folder of the link to `zutto`, the app's tool, which the shell is told
    /// (`ToolFolder`) when the tool is there and the holder was not started through
    /// `ssh`, or `nil`.
    public var tools: String?

    /// The folder the scripts of the shell integration are written under, which the
    /// shell then reads as it starts (`ShellIntegration`), when it is a shell that
    /// has one (`IntegratedShell`), or `nil` for a shell that is started as it is.
    public var integration: String?

    public init(
        directory: String? = nil,
        program: String? = nil,
        input: String? = nil,
        tools: String? = nil,
        integration: String? = nil
    ) {
        self.directory = directory
        self.program = program
        self.input = input
        self.tools = tools
        self.integration = integration
    }

    static let option = "--shell"
    static let directoryOption = "--shell-in"
    static let programOption = "--shell-program"
    static let inputOption = "--shell-input"
    static let toolsOption = "--shell-tools"
    static let integrationOption = "--shell-integration"

    /// How long the directory is looked for before the holder says it listens: one
    /// on a volume that does not answer is given up for the home folder. The scripts
    /// of the shell integration are given as long to be written, meanwhile.
    static let directoryLimit = Duration.seconds(1)

    /// The language a shell gets when none is set, as the window's has.
    static let fallbackLanguage = "en_US.UTF-8"

    /// Variables of the holder's own process that are not passed on to its shell, as
    /// `HostShell` leaves them: `ZUTTO_AGENT_KIND` (`AgentKind`), which a holder of a
    /// Linux agent inherits from its daemon, among them, so that a `zutto-session
    /// connect` in the shell reaches the person's own agent.
    private static let leftBehind: Set = ["LIBDISPATCH_LOG", AgentKind.variable, "PWD", "OLDPWD", "SHLVL", "_"]

    /// The words on the holder's command line.
    var words: [String] {
        [Self.option]
            + (directory.map { [Self.directoryOption, $0] } ?? [])
            + (program.map { [Self.programOption, $0] } ?? [])
            + (input.flatMap(Self.typeable).map { [Self.inputOption, $0] } ?? [])
            + (tools.map { [Self.toolsOption, $0] } ?? [])
            + (integration.map { [Self.integrationOption, $0] } ?? [])
    }

    /// The line when it can be typed: not empty, and without control characters,
    /// which would type more than the line.
    static func typeable(_ input: String) -> String? {
        guard !input.isEmpty, !input.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) else {
            return nil
        }

        return input
    }

    /// The shell of the words that follow `--ready-fd N`, or `nil` for words that are
    /// not one. No words is no shell.
    init?(words: [String]) {
        guard words.first == Self.option, words.count % 2 == 1 else {
            return nil
        }

        var shell = HolderShell()

        for index in stride(from: 1, to: words.count, by: 2) {
            switch words[index] {
            case Self.directoryOption where words[index + 1].hasPrefix("/"):
                shell.directory = words[index + 1]

            case Self.programOption where words[index + 1].hasPrefix("/"):
                shell.program = words[index + 1]

            case Self.inputOption where Self.typeable(words[index + 1]) != nil:
                shell.input = words[index + 1]

            case Self.toolsOption where words[index + 1].hasPrefix("/"):
                shell.tools = words[index + 1]

            case Self.integrationOption where words[index + 1].hasPrefix("/"):
                shell.integration = words[index + 1]

            default:
                return nil
            }
        }

        self = shell
    }

    /// What the holder starts, on its machine.
    ///
    /// - Parameter version: The agent's version, for `TERM_PROGRAM_VERSION`.
    func start(on machine: HostMachine, version: String) async -> ShellStart {
        let executable = program ?? Self.shell(on: machine)
        let home = machine.account?.home ?? machine.environment["HOME"] ?? "/"
        async let found = Self.existing(directory)
        async let written = Self.scripts(under: integration, for: executable)

        var variables = Self.variables(on: machine, shell: executable, version: version, tools: tools)

        // Last, so that the shell's script puts back what the shell would have had.
        if let scripts = await written {
            ShellIntegration.add(scripts, forShellAt: executable, to: &variables)
        }

        return ShellStart(
            executable: executable,
            environment: variables.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" },
            name: "-" + (executable.split(separator: "/").last.map(String.init) ?? executable),
            directory: await found ?? home
        )
    }

    /// The account's shell, then `SHELL`, then `/bin/sh`.
    private static func shell(on machine: HostMachine) -> String {
        let named = [machine.account?.shell, machine.environment["SHELL"]]

        for case let shell? in named where shell.hasPrefix("/") && machine.canRun(shell) {
            return shell
        }

        return HostShell.fallbackShell
    }

    private static func variables(on machine: HostMachine, shell: String, version: String, tools: String?) -> [String: String] {
        let throughSSH = machine.environment["SSH_CONNECTION"] != nil

        var variables = machine.environment.filter { name, _ in
            guard !leftBehind.contains(name) else {
                return false
            }

            return !name.hasPrefix("SSH_") || (name == "SSH_AUTH_SOCK" && !throughSSH)
        }

        variables["SHELL"] = shell
        variables.merge(TerminalVariables.entries(version: version)) { _, ofTheTerminal in ofTheTerminal }
        variables.merge(TerminalVariables.unlessSet) { own, _ in own }

        let fallbacks = [
            "HOME": machine.account?.home,
            "USER": machine.account?.name,
            "LOGNAME": machine.account?.name,
            "LANG": fallbackLanguage,
        ]

        for case let (name, value?) in fallbacks where variables[name, default: ""].isEmpty {
            variables[name] = value
        }

        // A shell reached through `ssh` is another machine's to configure.
        if let tools, !throughSSH, machine.canRun(tools + "/" + ToolFolder.toolName) {
            ToolFolder.add(tools, to: &variables)
        }

        return variables
    }

    /// The scripts of the shell integration, written under the folder within the
    /// limit, or `nil` when they could not be, for no folder, for a program that has
    /// none, and for a shell that cannot be handed its script on this machine
    /// (`ShellIntegration.suits`): the shell is then started without them.
    private static func scripts(under folder: String?, for executable: String) async -> String? {
        guard let folder else {
            return nil
        }

        let written = await TimeLimit.result(within: directoryLimit) {
            ShellIntegration.scripts(forShellAt: executable, under: folder)
        }

        return written ?? nil
    }

    /// The directory when it is one, within the limit.
    private static func existing(_ directory: String?) async -> String? {
        guard let directory else {
            return nil
        }

        let found = await TimeLimit.result(within: directoryLimit) {
            var isDirectory: ObjCBool = false

            return FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory) && isDirectory.boolValue
        }

        return found == true ? directory : nil
    }
}
