//
//  CatalogValuesTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a newer agent or Zutto may write that this one does not know, which is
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

    /// A folder or a workspace with fields a later version adds is read as it is.
    @Test func foldersWithFieldsThatAreNotKnownAreRead() {
        let folder = #"{"id":"\#(CatalogSamples.folderID)","name":"Infra","color":"red","parent":null}"#

        #expect(CatalogSamples.read(CatalogFolder.self, folder) == CatalogSamples.folder)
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
        #expect(CatalogVersion.current.spoken(with: .current) == 4)

        // From 0.1.6 on, an end before it is refused, 0.1.4's and 0.1.5's too, and
        // the hand-over's version is none of this build's.
        #expect(CatalogVersion.current.spoken(with: CatalogVersion(version: 2, minVersion: 2)) == nil)
        // An unreleased build's version 3 counted each kind by itself.
        #expect(CatalogVersion.current.spoken(with: CatalogVersion(version: 3, minVersion: 3)) == nil)
        #expect(CatalogVersion.current.spoken(with: .handover) == nil)
    }

    // MARK: Places

}
