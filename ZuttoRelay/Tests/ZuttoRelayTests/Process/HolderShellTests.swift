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
}
