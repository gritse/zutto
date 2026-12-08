//
//  CatalogValuesTests.swift
//  HangarRelayTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What a newer agent or Hangar may write that this one does not know, which is
/// skipped and never an error; which versions two ends speak; and where the catalog,
/// its lock and the agent's socket are.
struct CatalogValuesTests {
    // MARK: What is not known

    @Test func requestWithFieldsThatAreNotKnownIsRead() {
        let line = #"{"ask":"rename","id":5,"name":"Home","workspace":"\#(CatalogSamples.workspaceID)","later":{"a":[1]},"hint":"x"}"#

        #expect(CatalogSamples.read(CatalogRequest.self, line) == .rename(id: 5, workspace: CatalogSamples.workspaceID, to: "Home"))
    }

    @Test func requestWithAnAskThatIsNotKnownIsReadAsOneToRefuse() {
        #expect(CatalogSamples.read(CatalogRequest.self, #"{"ask":"juggle","id":3}"#) == CatalogRequest(ask: "juggle", id: 3))
    }

    @Test(arguments: ["", "hello", "[]", #"{"id":3}"#, #"{"ask":7}"#])
    func whatIsNoRequestIsNotReadAsOne(line: String) {
        #expect(CatalogSamples.read(CatalogRequest.self, line) == nil)
    }

    @Test func eventsWorkspacesAndSessionsWithFieldsThatAreNotKnownAreRead() {
        let workspace = #"{"id":"\#(CatalogSamples.workspaceID)","number":3,"name":"Work","icon":"hammer","color":"blue","pinned":true}"#
        let session = String(CatalogSamples.sessionLine.dropLast()) + #","pid":4321,"later":{}}"#
        let line = #"{"event":"snapshot","revision":2,"workspaces":[\#(workspace)],"sessions":[\#(session)],"by":"agent"}"#
        var snapshot = CatalogEvent.snapshot(CatalogSamples.catalog(revision: 2))

        snapshot.catalogID = nil
        snapshot.statuses = nil

        #expect(CatalogSamples.read(CatalogEvent.self, line) == snapshot)
    }

    @Test func eventThatIsNotKnownIsReadWithItsWord() {
        #expect(CatalogSamples.read(CatalogEvent.self, #"{"event":"weather","revision":4,"sun":true}"#) == CatalogEvent(event: "weather", revision: 4))
    }

    @Test func stateThatIsNotKnownIsKeptAsItsWord() {
        let line = CatalogSamples.sessionLine.replacingOccurrences(of: "\"running\"", with: "\"sleeping\"")
        let session = CatalogSamples.read(CatalogSession.self, line)

        #expect(session?.state == CatalogSessionState(rawValue: "sleeping"))
        #expect(session.map(CatalogSamples.line) == line)
    }

    @Test func replyWithFieldsThatAreNotKnownIsRead() {
        let line = #"{"id":3,"status":0,"revision":13,"uptime":12.5,"catalog":{"version":4,"min_version":2,"wire":9}}"#
        var reply = CatalogReply.done(id: 3, revision: 13)

        reply.catalog = CatalogVersion(version: 4, minVersion: 2)

        #expect(CatalogSamples.read(CatalogReply.self, line) == reply)
    }

    // MARK: Versions

    @Test func twoEndsSpeakTheLowerNewestVersionThatBothStillSpeak() {
        let current = CatalogVersion(version: 2, minVersion: 1)

        #expect(current.spoken(with: CatalogVersion(version: 1, minVersion: 1)) == 1)
        #expect(current.spoken(with: CatalogVersion(version: 5, minVersion: 2)) == 2)
        #expect(current.spoken(with: CatalogVersion(version: 5, minVersion: 3)) == nil)
        #expect(CatalogVersion(version: 5, minVersion: 3).spoken(with: current) == nil)
        #expect(CatalogVersion.current.spoken(with: .current) == 1)
    }

    // MARK: Places

    @Test func catalogAndItsLockAreInTheBuildsFolderInApplicationSupport() {
        let support = URL(fileURLWithPath: "/Users/me/Library/Application Support")
        let release = CatalogPlace(of: .release, in: support)
        let debug = CatalogPlace(of: .debug, in: support)

        #expect(release.file == "/Users/me/Library/Application Support/Hangar/Catalog/catalog.json")
        #expect(release.lock == "/Users/me/Library/Application Support/Hangar/Catalog/lock")
        #expect(debug.file == "/Users/me/Library/Application Support/Hangar.debug/Catalog/catalog.json")
        #expect(debug.lock == "/Users/me/Library/Application Support/Hangar.debug/Catalog/lock")
    }

    @Test func agentListensOnOneSocketForEachBuildBesideItsSessions() {
        #expect(AgentSocket.path(of: .release, in: "/var/folders/xy/T/") == "/var/folders/xy/T/hangar/agent")
        #expect(AgentSocket.path(of: .debug, in: "/var/folders/xy/T/") == "/var/folders/xy/T/hangar-debug/agent")
        #expect(AgentSocket.path(of: .debug).hasPrefix(DaemonSocket.userTemporaryFolder))
    }

    /// The agent's socket is beside the daemon's, also for a daemon on a socket of
    /// its own.
    @Test func agentSocketIsBesideTheDaemonsSocket() {
        let build = ProgramBuild(text: "bc945e6c102b83b836e3e92d5a008b9c773810b5")
        let daemon = DaemonSocket.path(of: .debug, agent: build, in: "/var/folders/xy/T/")

        #expect(AgentSocket.path(besideDaemon: daemon) == AgentSocket.path(of: .debug, in: "/var/folders/xy/T/"))
        #expect(AgentSocket.path(besideDaemon: "/t/tests/d") == "/t/tests/agent")
    }
}
