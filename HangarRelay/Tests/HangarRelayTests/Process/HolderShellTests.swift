//
//  HolderShellTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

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
            "TERM_PROGRAM=Hangar",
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
}
