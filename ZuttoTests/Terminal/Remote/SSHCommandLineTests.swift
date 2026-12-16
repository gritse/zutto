//
//  SSHCommandLineTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The argument lists `ssh` is started with, word for word: they are what reaches the
/// system, with no shell in between, and what a person's ssh setup is read against.
struct SSHCommandLineTests {
    private static let session = SessionID(build: .debug, uuid: UUID(uuidString: "8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91")!)
    private static let name = "zutto-debug-8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"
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

    /// `sh` is handed one word whatever the login shell, which looks on the `PATH`
    /// and then in `~/.local/bin`; a Debug Zutto reaches an agent of its own kind.
    @Test func aLinuxMachinesAgentIsZuttoSessionOfTheBuildKindThatAsks() throws {
        let riding = Self.common + Self.alive + ["-o", "ControlMaster=no", "--", "playground"]

        #expect(try commands().connectAgent(of: .release) == riding + [
            #"sh -c 'export PATH="$PATH:$HOME/.local/bin"; exec zutto-session connect'"#,
        ])
        #expect(try commands().connectAgent(of: .debug) == riding + [
            #"sh -c 'export PATH="$PATH:$HOME/.local/bin"; exec env ZUTTO_AGENT_KIND=debug zutto-session connect'"#,
        ])
    }

    /// The socket is quoted for `sh`, and the whole line for the login shell.
    @Test func aLinuxMachinesHolderIsAttachedToByItsSocket() throws {
        let socket = "/tmp/zutto-1000/agent-debug/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"
        let start = #"sh -c 'export PATH="$PATH:$HOME/.local/bin"; exec env ZUTTO_AGENT_KIND=debug zutto-session attach '\''"#

        #expect(try commands().attach(socket, of: .debug).last == start + socket + #"'\'''"#)
        #expect(try commands().attach("/tmp/it's", of: .release).last?.hasSuffix(#"attach '\''/tmp/it'\''\'\'''\''s'\'''"#) == true)
    }

    @Test func commandsOfTheSessionProgramRideTheSharedConnectionAndNeverMakeIt() throws {
        let riding = Self.common + ["-o", "ControlMaster=no", "--", "playground", "zutto-session"]

        #expect(try commands().start(Self.session) == riding + ["start", Self.name])
        #expect(try commands().connect(Self.session) == riding + ["connect", Self.name])
        #expect(try commands().end(Self.session) == riding + ["end", Self.name])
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

        for arguments in [commands.open, commands.start(Self.session), commands.connect(Self.session), commands.end(Self.session)] {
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
            commands.open, commands.close, commands.check,
            commands.start(Self.session), commands.connect(Self.session), commands.end(Self.session),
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

        for arguments in [commands.open, commands.start(Self.session), commands.connect(Self.session), commands.end(Self.session)] {
            #expect(arguments.starts(with: ["-S", Self.socket, "-o", "BatchMode=yes"]))
        }
    }

    /// A session's name is what the machine's shell reads, and has nothing in it
    /// that a shell would take for anything but a word.
    @Test func sessionsNameOnAnotherMachineIsItsBuildAndItsIDAndNeedsNoQuoting() {
        #expect(Self.session.remoteName == Self.name)
        #expect(SessionFolder.isName(Self.session.remoteName))
        #expect(SessionID(build: .release, uuid: Self.session.uuid).remoteName == "zutto-8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91")
        #expect(SessionBuild.allCases.allSatisfy { SessionFolder.isName(SessionID(build: $0, uuid: UUID()).remoteName) })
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
        let line = "sh -c " + SSHCommandLine.stagingScript.shellQuoted + " zutto-image png 22272 0a1b2c3d"

        #expect(try commands().stageImage(extension: "png", bytes: 22272, token: "0a1b2c3d") == Self.common + Self.alive + ["-o", "ControlMaster=no", "--", "playground", line])
    }

    @Test func anImageIsKeptOnAMacTheSameWayOverItsKeptAliveConnection() throws {
        let line = "sh -c " + SSHCommandLine.stagingScript.shellQuoted + " zutto-image jpg 5 ffffffff"

        #expect(try macCommands().stageImage(extension: "jpg", bytes: 5, token: "ffffffff") == Self.common + Self.alive + ["-o", "ControlMaster=no", "--", "work-mac", line])
    }

    @Test func theStagingLineIsOneLineNoShellReadsInsideItsQuotes() {
        let script = SSHCommandLine.stagingScript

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

    @Test func imagesThatWereKeptAreRemovedByTheirPathsQuoted() throws {
        #expect(try commands().removeImages(["/run/user/1000/zutto-images/image-1.png", "/a b/image-2.png"]) == Self.common + Self.alive + [
            "-o", "ControlMaster=no", "--", "playground", "rm -f -- '/run/user/1000/zutto-images/image-1.png' '/a b/image-2.png'",
        ])
    }
}
