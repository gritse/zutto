//
//  AgentCommandTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay

/// The words that run a machine's agent there, apart from how the machine is reached.
/// What `ssh` is started with around them is in `SSHCommandLineTests`.
struct AgentCommandTests {
    private static let socket = "/tmp/zutto-1000/agent/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"

    /// The link in double quotes, so that the Mac's shell puts the home folder in and
    /// keeps the space, then the agent's words, a socket in single quotes.
    @Test func onAMacTheWordsAreTheLinkOfTheBuildKindAndTheAgentsWords() {
        let link = #""$HOME/Library/Application Support/Zutto/bin/zutto-session""#
        let debugLink = #""$HOME/Library/Application Support/Zutto.debug/bin/zutto-session""#

        #expect(AgentCommand.connect(on: .mac, of: .release).words == [link, "connect"])
        #expect(AgentCommand.connect(on: .mac, of: .debug).words == [debugLink, "connect"])
        #expect(AgentCommand.attach(Self.socket, on: .mac, of: .release).words == [link, "attach", "'\(Self.socket)'"])
        #expect(AgentCommand.attach("/tmp/it's", on: .mac, of: .debug).words == [debugLink, "attach", #"'/tmp/it'\''s'"#])
    }

    /// One word, the line `sh` is handed, whatever the login shell.
    @Test func onLinuxTheWordsAreOneLineForSh() {
        #expect(AgentCommand.connect(on: .linux, of: .release).words == [AgentCommand.linuxLine(["connect"], of: .release)])
        #expect(AgentCommand.connect(on: .linux, of: .debug).words == [AgentCommand.linuxLine(["connect"], of: .debug)])
        #expect(AgentCommand.attach(Self.socket, on: .linux, of: .debug).words == [AgentCommand.linuxLine(["attach", "'\(Self.socket)'"], of: .debug)])
        #expect(AgentCommand.connect(on: .linux, of: .release).words.first?.hasPrefix("sh -c '") == true)
    }

    /// `ssh` hands the machine's shell its last arguments as one line, with a space
    /// between them: whoever reaches the machine without `ssh` hands it the same.
    @Test func theLineIsTheWordsAsSSHHandsThemToTheMachinesShell() {
        let mac = AgentCommand.attach(Self.socket, on: .mac, of: .release)
        let linux = AgentCommand.connect(on: .linux, of: .debug)

        #expect(mac.line == #""$HOME/Library/Application Support/Zutto/bin/zutto-session" attach '\#(Self.socket)'"#)
        #expect(linux.line == AgentCommand.linuxLine(["connect"], of: .debug))
    }

    /// The words are `ssh`'s last arguments, as they are, behind the destination.
    @Test(arguments: [RemoteMachineKind.mac, .linux], [SessionBuild.release, .debug, .tests])
    func sshIsHandedTheWordsBehindTheDestination(kind: RemoteMachineKind, build: SessionBuild) throws {
        let path = SSHControlPath(folder: "/var/folders/x3/abc/T/zutto-ssh", name: "0123456789abcdef")
        let commands = SSHCommandLine(controlPath: path, destination: try RemoteDestination("work"), kind: kind)

        for (arguments, command) in [
            (commands.connectAgent(of: build), AgentCommand.connect(on: kind, of: build)),
            (commands.attach(Self.socket, of: build), AgentCommand.attach(Self.socket, on: kind, of: build)),
        ] {
            let separator = try #require(arguments.firstIndex(of: "--"))

            #expect(arguments == commands.agent(command))
            #expect(Array(arguments[(separator + 1)...]) == ["work"] + command.words)
        }
    }
}
