//
//  SSHCommandLineTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The argument lists `ssh` is started with, word for word: they are what reaches the
/// system, with no shell in between, and what a person's ssh setup is read against.
struct SSHCommandLineTests {
    private static let path = SSHControlPath(folder: "/var/folders/x3/abc/T/zutto-ssh", name: "0123456789abcdef")
    private static let socket = "/var/folders/x3/abc/T/zutto-ssh/0123456789abcdef"

    private func commands(to destination: String = "playground", at path: SSHControlPath = SSHCommandLineTests.path) throws -> SSHCommandLine {
        SSHCommandLine(controlPath: path, destination: try RemoteDestination(destination))
    }

    private static let common = [
        "-S", socket,
        "-o", "BatchMode=yes",
        "-o", "ConnectTimeout=10",
        "-o", "ClearAllForwardings=yes",
        "-o", "RemoteCommand=none",
        "-o", "SessionType=default",
        "-o", "StdinNull=no",
        "-o", "ForkAfterAuthentication=no",
        "-T", "-a", "-x",
        "-e", "none",
    ]

    /// Kept alive: its agent's connection lasts as long as the window.
    @Test func openMakesTheSharedConnectionAndRunsNothing() throws {
        #expect(try commands().open == Self.common + Self.alive + [
            "-o", "ControlMaster=auto", "-o", "ControlPersist=600", "--", "playground", "true",
        ])
    }

    @Test func keeperIsTheProcessThatSSHNames() {
        #expect(SSHCommandLine.keeper(in: "Master running (pid=70985)\r\n") == 70985)
        #expect(SSHCommandLine.keeper(in: "Control socket connect(/tmp/s): No such file or directory") == nil)
        #expect(SSHCommandLine.keeper(in: "Master running (pid=99999999999)") == nil)
        #expect(SSHCommandLine.keeper(in: "") == nil)
    }

    /// It rides the shared connection or fails: a connection of its own, which `ssh` makes
    /// where it finds none, would go through a program that ends at once.
    @Test func proveRunsNothingThroughTheSharedConnectionAlone() throws {
        #expect(try commands().prove == Self.common + Self.alive + [
            "-o", "ControlMaster=no", "-o", "ProxyCommand=/usr/bin/false", "--", "playground", "true",
        ])
    }

    /// `sh` is handed one word whatever the login shell, which looks on the `PATH`
    /// and then in `~/.local/bin`, checks that the program can be run, and runs it; a
    /// Debug Zutto reaches an agent of its own kind, and a Release one says the
    /// person's own, whatever the login's environment says.
    @Test func aLinuxMachinesAgentIsZuttoSessionOfTheBuildKindThatAsks() throws {
        let riding = Self.common + Self.alive + ["-o", "ControlMaster=no", "--", "playground"]
        let finding = #"export PATH="$PATH:$HOME/.local/bin"; p=$(command -v zutto-session) || { echo "sh: zutto-session: not found" >&2; exit 127; }; "#

        #expect(try commands().connectAgent(of: .release) == riding + [
            "sh -c '" + finding + AgentCommand.runnableCheck + #"; exec env ZUTTO_AGENT_KIND= "$p" connect'"#,
        ])
        #expect(try commands().connectAgent(of: .debug) == riding + [
            "sh -c '" + finding + AgentCommand.runnableCheck + #"; exec env ZUTTO_AGENT_KIND=debug "$p" connect'"#,
        ])
    }

    /// The socket is quoted for `sh`, and the whole line for the login shell.
    @Test func aLinuxMachinesHolderIsAttachedToByItsSocket() throws {
        let socket = "/tmp/zutto-1000/agent-debug/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"
        let end = #"; exec env ZUTTO_AGENT_KIND=debug "$p" attach '\''"#

        #expect(try commands().attach(socket, of: .debug).last?.hasSuffix(end + socket + #"'\'''"#) == true)
        #expect(try commands().attach(socket, of: .debug).last?.contains(AgentCommand.runnableCheck) == true)
        #expect(try commands().attach(socket, of: .release).last?.contains(#"exec env ZUTTO_AGENT_KIND= "$p" attach "#) == true)
        #expect(try commands().attach("/tmp/it's", of: .release).last?.hasSuffix(#"attach '\''/tmp/it'\''\'\'''\''s'\'''"#) == true)
    }

    /// What the line does, run by this Mac's `sh` as a machine's login shell would run
    /// it, with a `zutto-session` of the test's in `~/.local/bin`: a script is run, a
    /// file the system cannot run is not, also one in the system's format for
    /// another kind of processor, and its lines are never read as a script, nor an
    /// empty file, which `sh` would run as an empty script; a missing one is 127.
    @Test func aLinuxMachinesLineRunsOnlyAProgramTheSystemCanRun() async throws {
        let home = try TemporaryFolder()
        let folder = home.url.path + "/.local/bin"
        let program = folder + "/zutto-session"
        let ran = home.url.path + "/ran"
        let line = AgentCommand.linuxLine([DaemonProgram.connectWord], of: .debug)

        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)

        func run() async throws -> ProcessRun {
            try await ProcessRunner.result(
                of: "/bin/sh",
                arguments: ["-c", line],
                environment: ["HOME": home.url.path, "PATH": "/usr/bin:/bin"],
                input: Data(),
                timeout: .seconds(10)
            )
        }

        func plant(_ bytes: [UInt8]) throws {
            try Data(bytes).write(to: URL(fileURLWithPath: program))
            chmod(program, 0o755)
        }

        #expect(try await run().status == RemoteStatus.notFound)

        try plant(Array("#!/bin/sh\necho \"ran $* as $ZUTTO_AGENT_KIND\"\n".utf8))

        let script = try await run()

        #expect(script.status == EXIT_SUCCESS)
        #expect(String(decoding: script.output, as: UTF8.self) == "ran connect as debug\n")

        // Lines a shell would run, behind bytes the system does not run: of no
        // format, and in its format for a kind of processor no Mac has (MIPS).
        let lines = Array("\ntouch \"$HOME/ran\"\n".utf8)
        let elf: [UInt8] = [0x7F, 0x45, 0x4C, 0x46] + Array(repeating: 0, count: 14) + [0x08, 0x00]

        for bytes in [[0x01, 0x02] + lines, elf + lines] {
            try plant(bytes)

            let refused = try await run()

            #expect(refused.status == RemoteStatus.notRunnable)
            #expect(String(decoding: refused.errors, as: UTF8.self).contains("is not a program this machine can run"))
            #expect(!FileManager.default.fileExists(atPath: ran))
        }

        try plant([])

        let empty = try await run()

        #expect(empty.status == RemoteStatus.notRunnable)
        #expect(String(decoding: empty.errors, as: UTF8.self) == "zutto-session: \(program) is empty\n")
    }

    // A Mac (`"kind": "mac"`): its agent's link, of the build kind that asks, and
    // its connections kept alive.

    private static let alive = ["-o", "ServerAliveInterval=15", "-o", "ServerAliveCountMax=3"]

    private func macCommands() throws -> SSHCommandLine {
        SSHCommandLine(controlPath: Self.path, destination: try RemoteDestination("work-mac"), kind: .mac)
    }

    @Test func aMacsSharedConnectionIsKeptAliveToo() throws {
        #expect(try macCommands().open == Self.common + Self.alive + [
            "-o", "ControlMaster=auto", "-o", "ControlPersist=600", "--", "work-mac", "true",
        ])
    }

    @Test func aMacsAgentIsReachedThroughTheLinkOfTheBuildKindThatAsks() throws {
        let riding = Self.common + Self.alive + ["-o", "ControlMaster=no", "--", "work-mac"]

        #expect(try macCommands().connectAgent(of: .debug) == riding + [#""$HOME/Library/Application Support/Zutto.debug/bin/zutto-session""#, "connect"])
        #expect(try macCommands().connectAgent(of: .release) == riding + [#""$HOME/Library/Application Support/Zutto/bin/zutto-session""#, "connect"])
    }

    /// The socket is the catalog's, quoted for the Mac's shell.
    @Test func aMacsHolderIsAttachedToByItsSocket() throws {
        let socket = "/var/folders/x3/abc/T/zutto-debug/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"
        let riding = Self.common + Self.alive + ["-o", "ControlMaster=no", "--", "work-mac"]

        #expect(try macCommands().attach(socket, of: .debug) == riding + [#""$HOME/Library/Application Support/Zutto.debug/bin/zutto-session""#, "attach", "'\(socket)'"])
        #expect(try macCommands().attach("/tmp/it's", of: .release).last == #"'/tmp/it'\''s'"#)
    }

    @Test func everyLoginLineKeepsItsConnectionAlive() throws {
        #expect(try macCommands().login.contains(" -o ServerAliveInterval=15 -o ServerAliveCountMax=3 "))
        #expect(try commands().login.contains(" -o ServerAliveInterval=15 -o ServerAliveCountMax=3 "))
    }

    @Test func machinesKindChoosesHowItsAgentIsReached() throws {
        let linux = RemoteMachine(name: "Playground", destination: try RemoteDestination("playground"), isEnabled: true)
        let mac = RemoteMachine(name: "Work", destination: try RemoteDestination("work-mac"), isEnabled: true, kind: .mac)

        #expect(SSHCommandLine(for: linux).kind == .linux)
        #expect(SSHCommandLine(for: mac).kind == .mac)
    }

    @Test func closeEndsTheSharedConnection() throws {
        #expect(try commands().close == ["-S", Self.socket, "-O", "exit", "--", "playground"])
    }

    /// Asked of the socket on this Mac alone: nothing is sent to the machine.
    @Test func checkAsksWhetherTheSharedConnectionIsThere() throws {
        #expect(try commands().check == ["-S", Self.socket, "-O", "check", "--", "playground"])
    }

    /// A person's config can make `ssh` run no command, read no input or go to the
    /// background for a host, as for a tunnel, and the command line does not undo
    /// that by itself: `open` would never return, and `connect` would read the end
    /// of its input at once. Every command that runs something says otherwise.
    @Test func everyCommandThatRunsSomethingUndoesWhatAConfigSetsForATunnel() throws {
        let commands = try commands()
        let undone = ["RemoteCommand=none", "SessionType=default", "StdinNull=no", "ForkAfterAuthentication=no"]

        for arguments in [commands.open, commands.connectAgent(of: .release), commands.attach("/tmp/s", of: .release)] {
            let separator = try #require(arguments.firstIndex(of: "--"))

            for option in undone {
                let place = try #require(arguments[..<separator].firstIndex(of: option))

                #expect(arguments[place - 1] == "-o")
            }
        }

        for option in undone {
            #expect(commands.login.contains(" -o \(option) "))
        }
    }

    /// Whatever passed the check as a destination is one argument, behind `--`,
    /// where `ssh` reads no option: no shell reads it, so nothing in it is a command.
    @Test(arguments: ["x;reboot", "$(reboot)", "claude@192.168.34.6", "ssh://me@attic:2222", "a'b", "host%h"])
    func destinationIsOneArgumentBehindTheEndOfTheOptions(destination: String) throws {
        let commands = try commands(to: destination)

        let all = [
            commands.open, commands.prove, commands.close, commands.check,
            commands.connectAgent(of: .release), commands.attach("/tmp/s", of: .release),
        ]

        for arguments in all {
            let separator = try #require(arguments.firstIndex(of: "--"))

            #expect(arguments[separator + 1] == destination)
            #expect(arguments.count { $0 == destination } == 1)
            #expect(!arguments[..<separator].contains { $0.contains(destination) })
        }
    }

    /// No command that runs in the background may ask the person anything, and each
    /// names the socket of the shared connection.
    @Test func everyCommandThatRunsUnseenIsInBatchModeOnTheSharedConnection() throws {
        let commands = try commands()

        for arguments in [commands.open, commands.connectAgent(of: .release), commands.attach("/tmp/s", of: .release)] {
            #expect(arguments.starts(with: ["-S", Self.socket, "-o", "BatchMode=yes"]))
        }
    }

    // MARK: The line a person enters

    /// The line is read by a shell, so the path and the destination are quoted. It
    /// is not in batch mode: `ssh` asks the person there.
    @Test func loginLineMakesTheSharedConnectionWithThePathAndTheDestinationQuoted() throws {
        #expect(try commands().login
            == "/usr/bin/ssh -S '/var/folders/x3/abc/T/zutto-ssh/0123456789abcdef' -o ControlMaster=auto -o ControlPersist=600 "
            + "-o ClearAllForwardings=yes -o ServerAliveInterval=15 -o ServerAliveCountMax=3 -o RemoteCommand=none -o SessionType=default -o StdinNull=no "
            + "-o ForkAfterAuthentication=no -a -x -- 'playground' true")
        #expect(try !commands().login.contains("BatchMode"))
    }

    @Test(arguments: [
        ("x;reboot", "'x;reboot'"),
        ("$(reboot)", "'$(reboot)'"),
        ("a'b", #"'a'\''b'"#),
        ("`id`", "'`id`'"),
    ])
    func destinationInTheLoginLineIsOneWordToAShell(destination: String, quoted: String) throws {
        #expect(try commands(to: destination).login.hasSuffix("-- \(quoted) true"))
    }

    @Test func pathWithAQuoteOrAPercentSignInItIsStillOneWordAndReadAsWritten() throws {
        let odd = SSHControlPath(folder: "/tmp/it's 100%", name: "0123456789abcdef")

        #expect(try commands(at: odd).login.contains(#"-S '/tmp/it'\''s 100%%/0123456789abcdef' -o"#))
        #expect(try commands(at: odd).open.starts(with: ["-S", "/tmp/it's 100%%/0123456789abcdef"]))
    }

    @Test(arguments: [("plain", "'plain'"), ("", "''"), ("two words", "'two words'"), ("'", #"''\'''"#)])
    func textIsQuotedForAShell(text: String, quoted: String) {
        #expect(text.shellQuoted == quoted)
    }

    // An image pasted into a tab on the machine: `sh` with the staging line in single
    // quotes, as one word for the machine's shell, and the image's extension.

    @Test func anImageIsKeptOnALinuxMachineByShOverTheSharedConnection() throws {
        let line = "sh -c " + FileStaging.script.shellQuoted + " zutto-image png 22272 0a1b2c3d"

        #expect(try commands().stageImage(extension: "png", bytes: 22272, token: "0a1b2c3d") == Self.common + Self.alive + ["-o", "ControlMaster=no", "--", "playground", line])
    }

    @Test func anImageIsKeptOnAMacTheSameWayOverItsKeptAliveConnection() throws {
        let line = "sh -c " + FileStaging.script.shellQuoted + " zutto-image jpg 5 ffffffff"

        #expect(try macCommands().stageImage(extension: "jpg", bytes: 5, token: "ffffffff") == Self.common + Self.alive + ["-o", "ControlMaster=no", "--", "work-mac", line])
    }

    @Test func theStagingLineIsOneLineNoShellReadsInsideItsQuotes() {
        let script = FileStaging.script

        let hasNewline = script.contains(where: \.isNewline)

        #expect(!hasNewline)
        #expect(!script.contains("'"))
        #expect(!script.contains("\\"))
        #expect(!script.contains("!"))
        #expect(script.contains("umask 077"))
        #expect(script.contains("set -C"))
        #expect(script.contains("-mmin +1440"))
        #expect(!script.contains("/tmp"))
    }

    /// Any other file, as the app for iOS keeps one: with what of its name goes into a path without quotes.
    @Test(arguments: [
        ("Report 2026 (final).pdf", "PDF", "pdf 5 report-2026-final-pdf-0a1b2c3d file"),
        ("Отчёт", "txt", "txt 5 otcet-0a1b2c3d file"),
        ("'; rm -rf ~", "a'b", "a-b 5 rm-rf-0a1b2c3d file"),
        ("…", "", "bin 5 0a1b2c3d file"),
    ])
    func anotherFileIsKeptUnderAPlainFormOfItsName(name: String, suffix: String, words: String) {
        let line = FileStaging.keep(.file(name: name), extension: suffix, bytes: 5, token: "0a1b2c3d")

        #expect(line == "sh -c " + FileStaging.script.shellQuoted + " zutto-image " + words)
    }

    @Test func imagesThatWereKeptAreRemovedByTheirPathsQuoted() throws {
        #expect(try commands().removeImages(["/run/user/1000/zutto-images/image-1.png", "/a b/image-2.png"]) == Self.common + Self.alive + [
            "-o", "ControlMaster=no", "--", "playground", "rm -f -- '/run/user/1000/zutto-images/image-1.png' '/a b/image-2.png'",
        ])
    }
}
