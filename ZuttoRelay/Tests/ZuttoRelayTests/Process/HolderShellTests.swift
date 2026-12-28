//
//  HolderShellTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The shell a holder of the catalog's starts by itself: its words on the command
/// line, and what it is on a machine.
struct HolderShellTests {
    /// A Mac's launch agent: a stale `SHELL`, the agent's socket of `ssh-agent`, no
    /// language.
    private static let mac = HostMachine(
        environment: [
            "HOME": "/Users/me",
            "PATH": "/usr/bin:/bin",
            "SHELL": "/bin/bash",
            "SSH_AUTH_SOCK": "/private/tmp/com.apple.launchd.x/Listeners",
            "PWD": "/",
            "USER": "me",
        ],
        account: HostAccount(name: "me", home: "/Users/me", shell: "/bin/zsh"),
        canRun: { ["/bin/bash", "/bin/zsh", "/bin/sh"].contains($0) }
    )

    @Test(arguments: [
        HolderShell(),
        HolderShell(directory: "/Users/me/a b"),
        HolderShell(directory: "/tmp", program: "/bin/cat"),
        HolderShell(directory: "/tmp", input: "CLAUDE_CONFIG_DIR='/a b' claude --resume 5d6e"),
        HolderShell(tools: "/Users/me/Library/Application Support/Zutto/bin"),
        HolderShell(integration: "/Users/me/Library/Application Support/Zutto/Catalog/shell-integration"),
        HolderShell(directory: "/tmp", program: "/bin/cat", input: "claude", tools: "/a/bin", integration: "/a/b c"),
    ])
    func wordsAreReadBack(shell: HolderShell) {
        #expect(HolderShell(words: shell.words) == shell)
    }

    @Test(arguments: [
        [],
        ["--shell-in", "/tmp"],
        ["--shell", "--shell-in"],
        ["--shell", "--shell-in", "relative"],
        ["--shell", "--colour", "red"],
        ["--shell", "--shell-input", "claude\rrm -rf ~"],
        ["--shell", "--shell-input", ""],
        ["--shell", "--shell-tools", "bin"],
        ["--shell", "--shell-integration", "shell-integration"],
        ["--shell", "--shell-integration"],
    ])
    func wordsThatAreNoShellAreRefused(words: [String]) {
        #expect(HolderShell(words: words) == nil)
    }

    @Test func theAccountsShellIsStartedWithTheMacsVariablesAndTheTerminals() async {
        let start = await HolderShell(directory: "/").start(on: Self.mac, version: "0.6")

        #expect(start.executable == "/bin/zsh")
        #expect(start.name == "-zsh")
        #expect(start.directory == "/")
        #expect(start.environment == [
            "CLAUDE_CODE_FORCE_TERMINAL_IMAGES=1",
            "COLORTERM=truecolor",
            "HOME=/Users/me",
            "LANG=en_US.UTF-8",
            "LOGNAME=me",
            "PATH=/usr/bin:/bin",
            "SHELL=/bin/zsh",
            "SSH_AUTH_SOCK=/private/tmp/com.apple.launchd.x/Listeners",
            "TERM=xterm-256color",
            "TERM_PROGRAM=Zutto",
            "TERM_PROGRAM_VERSION=0.6",
            "USER=me",
        ])
    }

    /// Claude Code is told to show images on a machine reached through `ssh` too, and
    /// a value the machine has of its own is not replaced, whatever it is.
    @Test(arguments: [(nil, "1"), ("0", "0"), ("", ""), ("1", "1")] as [(String?, String)])
    func aMachinesOwnChoiceOfImagesIsKept(own: String?, expected: String) async {
        let name = "CLAUDE_CODE_FORCE_TERMINAL_IMAGES"
        var machine = HostMachine.sample

        machine.environment[name] = own

        let start = await HolderShell().start(on: machine, version: "0.6")

        #expect(start.environment?.filter { $0.hasPrefix(name + "=") } == [name + "=" + expected])
    }

    /// Started through `ssh`, the agent's socket is that connection's, as the rest of
    /// `SSH_`, and goes.
    @Test func theSocketOfSSHAgentGoesWhenTheHolderCameThroughSSH() async {
        let start = await HolderShell().start(on: .sample, version: "0.6")

        #expect(start.environment?.contains { $0.hasPrefix("SSH_") } == false)
        #expect(start.environment?.contains("LANG=C.UTF-8") == true)
        #expect(start.directory == "/home/claude")
    }

    /// A Linux agent's holder inherits the kind its daemon was started with: its
    /// shell is not told it, so that a `zutto-session connect` there reaches the
    /// person's own agent, and nor are the notes of the shell that started it.
    @Test func theAgentsKindAndTheShellsNotesStayBehind() async {
        var machine = HostMachine.sample

        machine.environment[AgentKind.variable] = "debug"
        machine.environment["LIBDISPATCH_LOG"] = "NO"
        machine.environment["SHLVL"] = "2"
        machine.environment["_"] = "/home/claude/.local/bin/zutto-session"

        let start = await HolderShell().start(on: machine, version: "0.6")
        let names = start.environment?.map { $0.prefix { $0 != "=" } } ?? []

        #expect(!names.isEmpty)
        #expect(!names.contains(Substring(AgentKind.variable)))
        #expect(!names.contains("LIBDISPATCH_LOG"))
        #expect(!names.contains("SHLVL"))
        #expect(!names.contains("_"))
    }

    @Test func aDirectoryThatIsGoneIsTheHomeFolder() async {
        let start = await HolderShell(directory: "/no/such/folder", program: "/bin/cat").start(on: Self.mac, version: "0.6")

        #expect(start.directory == "/Users/me")
        #expect(start.executable == "/bin/cat")
        #expect(start.name == "-cat")
    }

    /// A line with a control character would type more than the line: the holder
    /// is not handed it.
    @Test func aLineThatCannotBeTypedIsLeftOff() {
        #expect(HolderShell(input: "claude\n--resume").words == ["--shell"])
    }

    /// The tool's folder is named and put last on the path, when the tool is there.
    @Test func theToolsFolderIsToldWhenTheToolIsThere() async {
        var mac = Self.mac
        let tools = "/Users/me/Library/Application Support/Zutto/bin"

        mac.canRun = { ["/bin/zsh", tools + "/zutto"].contains($0) }

        let start = await HolderShell(tools: tools).start(on: mac, version: "0.6")

        #expect(start.environment?.contains("ZUTTO_BIN_DIR=" + tools) == true)
        #expect(start.environment?.contains("PATH=/usr/bin:/bin:" + tools) == true)

        let without = await HolderShell(tools: "/nowhere").start(on: mac, version: "0.6")

        #expect(without.environment?.contains { $0.hasPrefix("ZUTTO_BIN_DIR=") } == false)
        #expect(without.environment?.contains("PATH=/usr/bin:/bin") == true)
    }

    /// A holder started through `ssh` is another machine's: its shell is told no tool.
    @Test func noToolsFolderThroughSSH() async {
        var machine = HostMachine.sample

        machine.canRun = { _ in true }

        let start = await HolderShell(tools: "/opt/zutto/bin").start(on: machine, version: "0.6")

        #expect(start.environment?.contains { $0.hasPrefix("ZUTTO_BIN_DIR=") } == false)
    }

    // MARK: The shell integration

    /// The names of the variables a shell is started with.
    private static func names(in start: ShellStart) -> Set<String> {
        Set((start.environment ?? []).map { String($0.prefix { $0 != "=" }) })
    }

    /// zsh is told the folder of its script, written under the folder the holder was
    /// handed, in place of the person's own, which the script puts back.
    @Test(.enabled(if: ShellIntegration.suits(.zsh), "LEFT OUT: this machine's own zsh startup file names ZDOTDIR, so zsh gets no script here"))
    func zshIsToldItsScriptWhichIsWrittenUnderTheFolder() async throws {
        let folder = try TemporaryFolder()
        let place = folder.url.path + "/shell-integration"
        var mac = Self.mac

        mac.environment["ZDOTDIR"] = "/Users/me/.config/zsh"

        let start = await HolderShell(integration: place).start(on: mac, version: "0.6")
        let scripts = place + "/" + ShellIntegration.fingerprint

        #expect(start.executable == "/bin/zsh")
        #expect(start.environment?.contains("ZDOTDIR=" + scripts + "/zsh") == true)
        #expect(start.environment?.contains("ZUTTO_ZSH_ZDOTDIR=/Users/me/.config/zsh") == true)
        #expect(FileManager.default.contents(atPath: scripts + "/zsh/.zshenv") == Data(ShellIntegration.zshScript.utf8))
    }

    /// A bash the integration is for, as one from Homebrew on a Mac, is started in
    /// POSIX mode with its script to read, and the tool's folder beside it as ever.
    @Test func bashIsToldItsScriptBesideTheToolsFolder() async throws {
        let folder = try TemporaryFolder()
        let tools = "/Users/me/Library/Application Support/Zutto/bin"
        var mac = Self.mac

        mac.account?.shell = "/opt/homebrew/bin/bash"
        mac.canRun = { ["/opt/homebrew/bin/bash", tools + "/zutto"].contains($0) }

        let start = await HolderShell(tools: tools, integration: folder.url.path).start(on: mac, version: "0.6")
        let script = folder.url.path + "/" + ShellIntegration.fingerprint + "/bash/zutto.bash"

        #expect(start.executable == "/opt/homebrew/bin/bash")
        #expect(start.name == "-bash")
        #expect(start.environment?.contains("ENV=" + script) == true)
        #expect(start.environment?.contains("POSIXLY_CORRECT=1") == true)
        #expect(start.environment?.contains("ZUTTO_BIN_DIR=" + tools) == true)
        #expect(start.environment == start.environment?.sorted())
        #expect(FileManager.default.isReadableFile(atPath: script))
    }

    /// Any other program is started as it is, and nothing is written for it: the
    /// program of the tests, and a shell without a script.
    @Test(arguments: ["/bin/cat", "/usr/bin/fish", "/bin/sh"])
    func programWithoutAScriptIsStartedAsItIs(program: String) async throws {
        let folder = try TemporaryFolder()
        let place = folder.url.path + "/shell-integration"
        let plain = await HolderShell(program: program).start(on: Self.mac, version: "0.6")
        let start = await HolderShell(program: program, integration: place).start(on: Self.mac, version: "0.6")

        #expect(start == plain)
        #expect(!FileManager.default.fileExists(atPath: place))
    }

    /// Without the word a shell is started as before, whichever it is.
    @Test func shellIsStartedAsItIsWithoutTheFolder() async {
        let start = await HolderShell().start(on: Self.mac, version: "0.6")

        #expect(Self.names(in: start).isDisjoint(with: ["ZDOTDIR", "ENV", "POSIXLY_CORRECT", "HISTFILE"]))
        #expect(!Self.names(in: start).contains { $0.hasPrefix("ZUTTO_") })
    }

    /// Scripts that cannot be written leave the shell as it is, and it starts.
    @Test func shellIsStartedAsItIsWhenItsScriptCannotBeWritten() async throws {
        let folder = try TemporaryFolder()
        let file = folder.url.path + "/a file"

        try Data().write(to: URL(fileURLWithPath: file))

        let plain = await HolderShell().start(on: Self.mac, version: "0.6")
        let start = await HolderShell(integration: file).start(on: Self.mac, version: "0.6")

        #expect(start == plain)
    }
}
