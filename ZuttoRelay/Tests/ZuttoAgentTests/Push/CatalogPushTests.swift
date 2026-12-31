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
        served.keeper.desk.endQuietStart()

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
        #expect(served.keeper.desk.decider.clients.apps.keys.sorted() == [zutto])

        #expect(await served.peer.ask(.presence(id: 5, CatalogPresence(zutto: zutto, seconds: 0)))?.status == SessionExitStatus.done)
        await waitUntil { served.sending.sent.count == 1 }
        #expect(served.sending.sent.count == 1)

        await served.daemon.end()
    }

    @Test func presenceThatIsWrongIsRefused() async throws {
        let served = try await served()
        let zutto = UUID().uuidString

        for wrong in [
            CatalogPresence(zutto: "start", seconds: 1),
            CatalogPresence(seconds: 1),
            CatalogPresence(zutto: zutto),
            CatalogPresence(zutto: zutto, seconds: -1),
            CatalogPresence(zutto: zutto, seconds: 601),
            CatalogPresence(zutto: zutto, seconds: 150, idle: -1),
            CatalogPresence(zutto: zutto, seconds: 150, idle: 601),
        ] {
            #expect(await served.peer.ask(.presence(id: 3, wrong))?.status == CatalogReply.notApplicableStatus)
        }

        #expect(served.keeper.desk.decider.clients.apps.isEmpty)
        #expect(await served.peer.ask(.presence(id: 4, CatalogPresence(zutto: zutto, seconds: 600, idle: 600)))?.status == SessionExitStatus.done)

        let said = served.keeper.desk.decider.clients.apps[zutto]

        #expect(said?.kind == CatalogClient.mac)
        #expect(said?.word.facts == [CatalogClient.idle: .secondsAgo(600)])

        await served.daemon.end()
    }

    // MARK: What apps say of themselves

    private static func mac(_ app: String, idle: Int = 0, away: String? = nil) -> CatalogRequest {
        .client(id: 0, CatalogClient(app: app, kind: CatalogClient.mac, facts: [CatalogClient.idle: .secondsAgo(idle)], away: away))
    }

    /// From an app's facts to a message: while somebody uses its Mac nothing comes, and once the
    /// app says that it goes, it does.
    @Test func appSaysWhatItKnowsAndTheAgentDecides() async throws {
        let served = try await served()
        let app = UUID().uuidString

        served.report([])
        #expect(await served.peer.ask(.pushSubscribe(id: 3, served.bench.push()))?.status == SessionExitStatus.done)
        #expect(await served.peer.ask(Self.mac(app.lowercased()))?.status == SessionExitStatus.done)
        #expect(served.keeper.desk.decider.clients.apps.keys.sorted() == [app])
        try await Task.sleep(for: .milliseconds(5))
        served.report([Self.blocked()])
        _ = await served.peer.ask(.ping(id: 4))
        #expect(served.keeper.desk.decider.underWay.isEmpty)

        var last = Self.mac(app, away: CatalogClient.quit)

        last.id = 5
        #expect(await served.peer.ask(last)?.status == SessionExitStatus.done)
        await waitUntil { served.sending.sent.count == 1 }
        #expect(served.sending.sent.count == 1)

        await served.daemon.end()
    }

    /// Without an id and a kind an app says nothing; anything else that is wrong costs itself.
    @Test func appWithoutAnIDOrAKindIsRefused() async throws {
        let served = try await served()
        let app = UUID().uuidString

        for client in [
            #"{}"#, "7", #"{"kind":"mac"}"#, #"{"app":"me","kind":"mac"}"#, #"{"app":3,"kind":"mac"}"#,
            #"{"app":"\#(app)"}"#, #"{"app":"\#(app)","kind":""}"#, #"{"app":"\#(app)","kind":["mac"]}"#,
            #"{"app":"\#(app)","kind":"\#(String(repeating: "k", count: 33))"}"#,
        ] {
            let count = served.peer.replies.count

            served.peer.send(line: #"{"ask":"client","id":11,"client":\#(client)}"#)
            await waitUntil { served.peer.replies.count > count }
            #expect(served.peer.replies.last?.status == CatalogReply.notApplicableStatus, "\(client)")
            #expect(served.peer.replies.last?.id == 11)
        }

        #expect(await served.peer.ask(CatalogRequest(ask: CatalogRequest.clientWord, id: 12))?.status == CatalogReply.notApplicableStatus)
        #expect(served.keeper.desk.decider.clients.apps.isEmpty)

        served.peer.send(line: #"{"ask":"client","id":13,"client":{"app":"\#(app)","kind":"toaster","facts":{"idle":"now","front":true},"visible":[1,"S"]}}"#)
        await waitUntil { served.peer.replies.contains { $0.id == 13 } }
        #expect(served.peer.replies.last?.status == SessionExitStatus.done)
        #expect(served.keeper.desk.decider.clients.apps[app]?.word.facts == ["front": .flag(true)])
        #expect(served.keeper.desk.decider.clients.apps[app]?.word.visible == ["S"])

        await served.daemon.end()
    }

    /// Each event that says what programs report has a mark, and an app that gives it back is taken
    /// to have heard as far: by this agent alone, and by nothing that only looks like one.
    @Test func appSawWhatItHadHeardOf() async throws {
        let served = try await served()
        let app = UUID().uuidString

        func isTold() -> Bool {
            served.keeper.desk.decider.phones.first?.told.isEmpty == false
        }

        var asked = 10

        func say(_ mark: String?) async {
            var client = CatalogClient(app: app, kind: CatalogClient.iphone, facts: [CatalogClient.front: .flag(true)], visible: [served.session])

            client.heard.now = mark
            asked += 1
            #expect(await served.peer.ask(.client(id: asked, client))?.status == SessionExitStatus.done)
        }

        served.report([])
        var push = served.bench.push(states: ["done"])

        push.rules = CatalogPushRules()
        #expect(await served.peer.ask(.pushSubscribe(id: 3, push))?.status == SessionExitStatus.done)
        #expect(await served.peer.ask(.subscribe(id: 4, since: 0))?.status == SessionExitStatus.done)

        let before = try #require(served.peer.events.last { $0.event == CatalogEvent.snapshotWord }?.mark)

        try await Task.sleep(for: .milliseconds(5))

        let now = Platform.wallClockMilliseconds() ?? 0

        served.report([CatalogProgramStatus(id: "", state: "done", app: "claude", entered: ["working": now - 1, "done": now])])
        await waitUntil { served.peer.events.contains { $0.event == CatalogEvent.statusWord && $0.statuses?.isEmpty == false } }

        let after = try #require(served.peer.events.last { $0.event == CatalogEvent.statusWord }?.mark)

        #expect(before != after)

        for wrong in [nil, before, "", after + "0", "x" + after, String(after.dropFirst()), after.replacingOccurrences(of: "-", with: "--")] {
            await say(wrong)
            #expect(!isTold(), "\(wrong ?? "none")")
        }

        await say(after)
        #expect(isTold())

        // One that comes back has the mark of all it is told then.
        let second = try await served.daemon.peer()

        #expect(await second.ask(.subscribe(id: 5, since: served.daemon.kept.revision, catalog: served.daemon.kept.id))?.status == SessionExitStatus.done)
        #expect(second.events.first { $0.event == CatalogEvent.statusWord }?.mark == after)

        await served.daemon.end()
    }

    /// An app is known by its connections: it goes on over the next one, and an old one that hangs
    /// and ends later takes nothing from it.
    @Test func appIsKnownOverItsConnections() async throws {
        let served = try await served()
        let app = UUID().uuidString
        let first = try await served.daemon.peer()
        let second = try await served.daemon.peer()

        func known() -> PushClient? {
            served.keeper.desk.decider.clients.apps[app]
        }

        #expect(await first.ask(Self.mac(app, idle: 1))?.status == SessionExitStatus.done)
        first.close()
        await waitUntil { known()?.connections.isEmpty == true }
        #expect(known()?.connections.isEmpty == true)

        #expect(await second.ask(Self.mac(app, idle: 2))?.status == SessionExitStatus.done)
        #expect(known()?.connections.isEmpty == false)

        // The machine is listed twice: the newest one speaks, whichever says something last.
        let third = try await served.daemon.peer()

        #expect(await third.ask(Self.mac(app, idle: 3))?.status == SessionExitStatus.done)
        #expect(await second.ask(Self.mac(app, idle: 4))?.status == SessionExitStatus.done)
        #expect(known()?.word.facts == [CatalogClient.idle: .secondsAgo(3)])
        second.close()
        await waitUntil { known()?.connections.count == 1 }
        #expect(known()?.connections.isEmpty == false)
        third.close()
        await waitUntil { known()?.connections.isEmpty == true }
        #expect(known()?.connections.isEmpty == true)

        // A connection on which no app said anything is none of the desk's.
        served.peer.close()
        await waitUntil { served.daemon.catalog.connections.isEmpty }
        #expect(served.keeper.desk.decider.clients.apps.count == 1)

        await served.daemon.end()
    }

    /// A phone goes to another network with its first word still under way: the connection it makes
    /// then speaks first, and the late word on the old one is an old one, though nothing was said on
    /// it before.
    @Test func connectionsHaveTheirOrderFromWhenTheyWereMade() async throws {
        let served = try await served()
        let app = UUID().uuidString
        let old = try await served.daemon.peer()
        let new = try await served.daemon.peer()

        #expect(await new.ask(Self.mac(app, idle: 2))?.status == SessionExitStatus.done)
        #expect(await old.ask(Self.mac(app, idle: 90))?.status == SessionExitStatus.done)
        #expect(served.keeper.desk.decider.clients.apps[app]?.word.facts == [CatalogClient.idle: .secondsAgo(2)])
        #expect(served.keeper.desk.decider.clients.apps[app]?.connections.count == 2)

        await served.daemon.end()
    }

    /// The app on a phone is left, and the system cuts its connection right behind its word: the
    /// agent hears it all the same, and nobody reads its answer.
    @Test func wordOfAConnectionThatIsCutRightBehindItIsHeard() async throws {
        let served = try await served()
        let app = UUID().uuidString
        let descriptor = try SessionSocket.connect(to: served.daemon.agentSocket)
        let hello = DaemonLine.encoded(CatalogRequest.hello())
        let word = DaemonLine.encoded(Self.mac(app, away: CatalogClient.quit))
        let known = served.daemon.catalog.connections.count

        #expect(hello.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) } == hello.count)
        await waitUntil { served.daemon.catalog.connections.count == known + 1 }

        // Nothing it was sent is read, not even the answer to `hello`: the hardest end there is.
        #expect(word.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) } == word.count)
        Platform.close(descriptor)

        await waitUntil { served.keeper.desk.decider.clients.apps[app]?.connections.isEmpty == true }
        #expect(served.keeper.desk.decider.clients.apps[app]?.word.away == .quit)
        #expect(served.keeper.desk.decider.clients.apps[app]?.connections.isEmpty == true)
        #expect(await served.peer.ask(.ping(id: 9))?.status == SessionExitStatus.done)

        await served.daemon.end()
    }

    /// An agent that hands the catalog over says so, and the next one, which knows nobody, holds
    /// everything until the apps found it.
    @Test func nextAgentKnowsNobodyAndWaits() async throws {
        let served = try await served()
        let app = UUID().uuidString

        #expect(await served.peer.ask(.pushSubscribe(id: 3, served.bench.push()))?.status == SessionExitStatus.done)
        #expect(await served.peer.ask(Self.mac(app))?.status == SessionExitStatus.done)
        served.keeper.close()

        var late = Self.mac(app)

        late.id = 21
        #expect(await served.peer.ask(late)?.status == CatalogReply.handingOverStatus)

        let next = PushDesk(file: CatalogFile(place: served.daemon.place), sessions: [served.session], log: .none)
        let now = try #require(next.clock())

        #expect(next.decider.phones.map(\.phone) == [served.bench.id])
        #expect(next.decider.phones.first?.rules == served.keeper.desk.decider.phones.first?.rules)
        #expect(next.decider.clients.apps.isEmpty)
        #expect(next.decider.quietUntil > now.steady + PushDecider.quietAtStart - 10_000)
        next.close()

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
