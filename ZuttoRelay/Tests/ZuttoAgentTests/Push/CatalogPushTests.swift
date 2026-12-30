//
//  CatalogPushTests.swift
//  ZuttoAgentTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoPush
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A phone that asks the agent on its socket to be told, with the agent in the test's own
/// process and holders that start nothing: from what a holder's watch says to a message the
/// phone opens.
@Suite(.serialized)
@MainActor
struct CatalogPushTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    @MainActor
    private struct Served {
        let daemon: ServedCatalog
        let peer: CatalogPeer
        let session: String
        let socket: String
        let sending = FakePushSending(.taken)
        let bench = PushPhoneBench()

        var keeper: CatalogKeeper {
            daemon.catalog.keeper
        }

        /// Says what a program reports, as the holder's watch does.
        func report(_ records: [CatalogProgramStatus]) {
            keeper.heard(.status(records), on: socket)
        }
    }

    /// A program that waits for the person since now.
    private static func blocked() -> CatalogProgramStatus {
        CatalogProgramStatus(id: "", state: "blocked", app: "claude", entered: ["blocked": Platform.wallClockMilliseconds() ?? 0])
    }

    /// A catalog with one session whose holder runs, and no wait at its start.
    private func served(workspace name: String? = nil) async throws -> Served {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let session = UUID().uuidString

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1, name: name)))
        _ = await peer.ask(.create(id: 2, session: session, in: Self.workspace, name: "build"))

        let socket = try #require(daemon.kept.session(session)?.socket)

        daemon.fakeHolding?.running[socket] = HolderProcess(pid: 4321, socket: socket, started: 1, executable: "/t/Zutto Agent")

        let served = Served(daemon: daemon, peer: peer, session: session, socket: socket)

        served.keeper.desk.sending = served.sending
        served.keeper.desk.take(.present(zutto: PushDecider.start, seconds: 0))

        return served
    }

    @Test func phoneIsToldWhatItAskedFor() async throws {
        let served = try await served(workspace: "Web")

        served.report([])

        let reply = await served.peer.ask(.pushSubscribe(id: 3, served.bench.push()))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(reply?.push == CatalogPushReport())
        try await Task.sleep(for: .milliseconds(5))
        served.report([Self.blocked()])
        await waitUntil { served.sending.sent.count == 1 }

        let content = try served.bench.opened(#require(served.sending.sent.first))

        #expect(content.kind == .blocked)
        #expect(content.catalog == served.daemon.kept.id)
        #expect(content.session == served.session)
        #expect(content.workspace == Self.workspace)
        #expect(content.workspaceName == "Web")
        #expect(content.tab == "build")
        #expect(content.app == "claude")

        #expect(await served.peer.ask(.pushTest(id: 4, phone: served.bench.id))?.push?.last?.result == "sent")
        #expect(await served.peer.ask(.pushUnsubscribe(id: 5, phone: served.bench.id))?.status == SessionExitStatus.done)
        #expect(await served.peer.ask(.pushTest(id: 6, phone: served.bench.id))?.status == CatalogReply.notApplicableStatus)

        await served.daemon.end()
    }

    /// While a Zutto says that somebody is at its Mac, nothing comes; once it says that nobody
    /// is, it does.
    @Test func zuttoSaysWhoIsAtTheMac() async throws {
        let served = try await served()
        let zutto = UUID().uuidString

        served.report([])
        #expect(await served.peer.ask(.pushSubscribe(id: 3, served.bench.push()))?.status == SessionExitStatus.done)
        #expect(await served.peer.ask(.presence(id: 0, CatalogPresence(zutto: zutto.lowercased(), seconds: 150)))?.status == SessionExitStatus.done)
        try await Task.sleep(for: .milliseconds(5))
        served.report([Self.blocked()])
        _ = await served.peer.ask(.ping(id: 4))
        #expect(served.keeper.desk.decider.underWay.isEmpty)
        #expect(served.keeper.desk.decider.presences.keys.sorted() == [zutto])

        #expect(await served.peer.ask(.presence(id: 5, CatalogPresence(zutto: zutto, seconds: 0)))?.status == SessionExitStatus.done)
        await waitUntil { served.sending.sent.count == 1 }
        #expect(served.sending.sent.count == 1)

        await served.daemon.end()
    }

    /// The decider has a name of its own among those that say it, which nobody else may take.
    @Test func presenceThatIsWrongIsRefused() async throws {
        let served = try await served()
        let zutto = UUID().uuidString

        for wrong in [
            CatalogPresence(zutto: PushDecider.start, seconds: 1),
            CatalogPresence(seconds: 1),
            CatalogPresence(zutto: zutto),
            CatalogPresence(zutto: zutto, seconds: -1),
            CatalogPresence(zutto: zutto, seconds: 601),
            CatalogPresence(zutto: zutto, seconds: 150, idle: -1),
            CatalogPresence(zutto: zutto, seconds: 150, idle: 601),
        ] {
            #expect(await served.peer.ask(.presence(id: 3, wrong))?.status == CatalogReply.notApplicableStatus)
        }

        #expect(served.keeper.desk.decider.presences.isEmpty)
        #expect(await served.peer.ask(.presence(id: 4, CatalogPresence(zutto: zutto, seconds: 600, idle: 600)))?.status == SessionExitStatus.done)

        // By the agent's own clock, when the word arrived.
        let input = try #require(served.keeper.desk.decider.lastInput)

        #expect(abs((Platform.wallClockMilliseconds() ?? 0) - 600_000 - input) < 10_000)
        #expect(await served.peer.ask(.presence(id: 5, CatalogPresence(zutto: zutto, seconds: 150)))?.status == SessionExitStatus.done)
        #expect(served.keeper.desk.decider.lastInput.map { $0 > input + 500_000 } == true)

        await served.daemon.end()
    }

    /// The desk hears a report that is no news, too: after a watch that was lost the first one
    /// says what was known before, and an empty one tells it that the watch is there.
    @Test func deskHearsWhatIsNoNews() async throws {
        let served = try await served()
        let standing = Self.blocked()

        served.report([])
        #expect(served.keeper.desk.decider.sessions[served.session]?.isWatched == true)

        served.report([standing])
        served.keeper.heard(.over, on: served.socket)
        #expect(served.keeper.desk.decider.sessions[served.session]?.isWatched == false)
        served.report([standing])
        #expect(served.keeper.desk.decider.sessions[served.session]?.isWatched == true)

        await served.daemon.end()
    }

    @Test func closedSessionIsForgotten() async throws {
        let served = try await served()

        served.report([Self.blocked()])
        #expect(served.keeper.desk.decider.sessions[served.session] != nil)
        #expect(await served.peer.ask(.close(id: 3, workspace: Self.workspace))?.status == SessionExitStatus.done)
        #expect(served.keeper.desk.decider.sessions.isEmpty)

        await served.daemon.end()
    }

    /// No subscriber is told how a phone is reached, nor is it in the catalog's file.
    @Test func phoneIsInNoSnapshotAndNoCatalog() async throws {
        let served = try await served()

        #expect(await served.peer.ask(.pushSubscribe(id: 3, served.bench.push()))?.status == SessionExitStatus.done)
        #expect(await served.peer.ask(.subscribe(id: 4, since: 0))?.status == SessionExitStatus.done)
        _ = await served.peer.ask(.ping(id: 5))

        let catalog = try String(contentsOfFile: served.daemon.place.file, encoding: .utf8)

        for text in served.peer.lines + [catalog] {
            #expect(!text.contains(served.bench.address))
            #expect(!text.contains(served.bench.keys.secret.text))
        }

        await served.daemon.end()
    }

    /// Nothing of a phone's comes into the log but its name.
    @Test func nothingSecretIsLogged() async throws {
        let recorded = LogLines()
        let daemon = try ServedCatalog(log: recorded.log)
        let peer = try await daemon.peer()
        let bench = PushPhoneBench()
        var wrong = bench.push()

        wrong.scheme = "another"
        daemon.catalog.keeper.desk.sending = FakePushSending(.removed)
        _ = await peer.ask(.pushSubscribe(id: 1, wrong))
        _ = await peer.ask(.pushSubscribe(id: 2, bench.push()))
        _ = await peer.ask(.pushTest(id: 3, phone: bench.id))
        await daemon.end()

        let lines = recorded.lines.joined(separator: "\n")

        #expect(lines.contains("Test iPhone"))

        for secret in [bench.address, bench.keys.secret.text, bench.keys.recipient.publicKeyBytes.base64URL] {
            #expect(!lines.contains(secret))
        }
    }

    /// A message that is asked for waits for a server, and its connection does not: an app
    /// takes one whose `ping` is not answered for dead.
    @Test func connectionReadsOnWhileATestIsOnItsWay() async throws {
        let served = try await served()
        let held = HeldPushSending()

        served.keeper.desk.sending = held
        #expect(await served.peer.ask(.pushSubscribe(id: 3, served.bench.push()))?.status == SessionExitStatus.done)
        served.peer.send(.pushTest(id: 4, phone: served.bench.id))
        await waitUntil { held.sent.count == 1 }

        #expect(await served.peer.ask(.ping(id: 5))?.status == SessionExitStatus.done)
        #expect(await served.peer.ask(.pushTest(id: 6, phone: served.bench.id))?.status == CatalogReply.notApplicableStatus)
        #expect(!served.peer.replies.contains { $0.id == 4 })
        #expect(held.sent.count == 1)

        held.answer(0, .taken)
        await waitUntil { served.peer.replies.contains { $0.id == 4 } }
        #expect(served.peer.replies.first { $0.id == 4 }?.push?.last?.result == "sent")

        // And another one after it.
        served.peer.send(.pushTest(id: 7, phone: served.bench.id))
        await waitUntil { held.sent.count == 2 }
        #expect(held.sent.count == 2)

        // Who asked is gone before the answer: nothing is noted of it.
        served.peer.close()
        await waitUntil { served.daemon.catalog.connections.isEmpty }
        held.answer(1, .removed)
        try await Task.sleep(for: .milliseconds(50))
        #expect(served.keeper.desk.decider.phones.count == 1)

        await served.daemon.end()
    }

    /// Why no version of the protocol is raised for it: an agent that does not know an `ask`
    /// says so with the request's id, whatever else is in the line, and the connection goes on.
    @Test func agentThatDoesNotKnowAnAskSaysSoAndGoesOn() async throws {
        let served = try await served()

        served.peer.send(line: #"{"ask":"push_later","id":7,"push":{"phone":"x","delay":1},"later":{"a":[1]}}"#)
        await waitUntil { served.peer.replies.contains { $0.id == 7 } }
        #expect(served.peer.replies.first { $0.id == 7 }?.status == SessionExitStatus.usage)
        #expect(await served.peer.ask(.ping(id: 8))?.status == SessionExitStatus.done)

        await served.daemon.end()
    }
}
