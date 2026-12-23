//
//  LinuxAgentPlacesTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Where a Linux machine's agent keeps what it keeps, as values: the kind it is, the
/// machine's name for its catalog, and paths a socket can have.
struct LinuxAgentPlacesTests {
    private static let machineID = "f39203e136b5473ab8cf2c53159fc1d7"

    @Test func usualAgentIsUnderZuttoAndAgent() {
        let places = LinuxAgentPlaces(home: "/home/ann", uid: 1000, machine: Self.machineID, kind: .usual)

        #expect(places.catalog == CatalogPlace(folder: "/home/ann/.local/share/zutto/catalog/\(Self.machineID)", lock: "/tmp/zutto-1000/agent/lock"))
        #expect(places.catalog.file == "/home/ann/.local/share/zutto/catalog/\(Self.machineID)/catalog.json")
        #expect(places.oldSessionsMark == "/home/ann/.local/share/zutto/catalog/\(Self.machineID)/old-sessions-ended")
        #expect(places.userFolder == "/tmp/zutto-1000")
        #expect(places.socketFolder == "/tmp/zutto-1000/agent")
        #expect(places.agentSocket == "/tmp/zutto-1000/agent/agent")
        #expect(places.daemonSocket(of: ProgramBuild(text: "7-1797289471123456")) == "/tmp/zutto-1000/agent/daemon-7-1797289471123456")
    }

    /// Another kind shares nothing with the person's own agent.
    @Test func anotherKindHasPlacesOfItsOwn() throws {
        let kind = try #require(AgentKind(name: "debug"))
        let places = LinuxAgentPlaces(home: "/home/ann/", uid: 1000, machine: "m", kind: kind)

        #expect(kind == .debug)
        #expect(places.catalogFolder == "/home/ann/.local/share/zutto-debug/catalog/m")
        #expect(places.socketFolder == "/tmp/zutto-1000/agent-debug")
        #expect(places.lock == "/tmp/zutto-1000/agent-debug/lock")
    }

    /// The scripts of the shell integration are beside the catalog. A home folder
    /// that is no absolute path, which `HOME` may be, gives a catalog that names no
    /// folder for them: a holder refuses a command line with a relative one, and the
    /// session would not start, so its shells are started as they are.
    @Test func catalogUnderARelativeHomeNamesNoFolderForTheScripts() {
        let usual = LinuxAgentPlaces(home: "/home/ann", uid: 1000, machine: "m", kind: .usual)

        #expect(usual.catalog.shellIntegration == "/home/ann/.local/share/zutto/catalog/m/shell-integration")

        for home in ["ann", "./ann", "~"] {
            let places = LinuxAgentPlaces(home: home, uid: 1000, machine: "m", kind: .usual)

            #expect(places.catalog.shellIntegration == nil, "\(home)")
        }

        #expect(CatalogPlace(folder: "catalog").shellIntegration == nil)

        // What is handed over is a word a holder takes.
        let folder = usual.catalog.shellIntegration
        let words = HolderShell(integration: folder).words

        #expect(HolderShell(words: words)?.integration == folder)
    }

    @Test func homeAtTheRootHasNoDoubleSlash() {
        let places = LinuxAgentPlaces(home: "/", uid: 0, machine: "m", kind: .usual)

        #expect(places.dataFolder == "/.local/share/zutto")
    }

    /// The longest uid and kind, a long build and a session's UUID still fit a
    /// socket's address, which holds 103 bytes and its end.
    @Test func everySocketsPathFitsAnAddress() throws {
        let kind = try #require(AgentKind(name: "abcdefghijklmnop"))
        let places = LinuxAgentPlaces(home: "/home/ann", uid: UInt32.max, machine: "m", kind: kind)
        let paths = [
            places.agentSocket,
            places.lock,
            places.daemonSocket(of: ProgramBuild(text: "999999-\(Int64.max)")),
            places.socketFolder + "/" + UUID().uuidString,
        ]

        for path in paths {
            #expect(path.utf8.count < 104, "\(path)")
        }
    }

    @Test(arguments: [
        ("debug", true),
        ("t0", true),
        ("abcdefghijklmnop", true),
        ("abcdefghijklmnopq", false),
        ("Debug", false),
        ("de-bug", false),
        ("../x", false),
        ("", false),
    ])
    func kindIsAShortNameOfLettersAndDigits(name: String, isOne: Bool) {
        #expect((AgentKind(name: name) != nil) == isOne)
    }

    @Test func environmentNamesTheKind() {
        #expect(AgentKind(environment: [:]) == .usual)
        #expect(AgentKind(environment: ["ZUTTO_AGENT_KIND": ""]) == .usual)
        #expect(AgentKind(environment: ["ZUTTO_AGENT_KIND": "debug"]) == .debug)
        #expect(AgentKind(environment: ["ZUTTO_AGENT_KIND": "a/b"]) == nil)
    }

    /// The machine's id names its catalog; without one, its host's name does, kept
    /// to what a folder's name may safely be.
    @Test(arguments: [
        (Self.machineID as String?, "build-box-7" as String?, Self.machineID),
        (nil, "build-box-7", "host-build-box-7"),
        ("", "box", "host-box"),
        (nil, "my box/../x", "host-mybox..x"),
        (nil, "..", "host-unknown"),
        (nil, nil, "host-unknown"),
        ("../../etc", nil, "....etc"),
    ])
    func machineIsItsIdOrItsHostsName(id: String?, hostName: String?, machine: String) {
        #expect(LinuxAgentPlaces.machine(id: id, hostName: hostName) == machine)
    }

    /// What a daemon that `connect` started says, as lines.
    @Test(arguments: [
        (AgentReadiness.serving, "serving\n"),
        (.kept, "kept\n"),
        (.failed("no catalog"), "error: no catalog\n"),
    ])
    func readinessIsOneLine(readiness: AgentReadiness, line: String) {
        #expect(readiness.line == line)
        #expect(AgentReadiness(line: line) == readiness)
        #expect(AgentReadiness(line: String(line.dropLast())) == readiness)
    }

    @Test func readinessOfAnotherLineIsNone() {
        #expect(AgentReadiness(line: "ready\n") == nil)
    }
}
