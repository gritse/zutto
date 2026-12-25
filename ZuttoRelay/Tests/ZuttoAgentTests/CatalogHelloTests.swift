//
//  CatalogHelloTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// How a connection to the agent's socket begins, and how long its lines may be:
/// `hello` with a version first, in time, and lines up to 8 MiB after it.
@Suite(.serialized)
@MainActor
struct CatalogHelloTests {
    /// A `ping` that is a line of this many bytes, with a field nobody knows.
    private static func longPing(id: Int, bytes: Int) -> String {
        let start = "{\"ask\":\"ping\",\"id\":\(id),\"pad\":\""

        return start + String(repeating: "p", count: bytes - start.utf8.count - 2) + "\"}"
    }

    @Test func helloSaysTheVersionsTheAgentAndItsCatalog() async throws {
        let daemon = try ServedCatalog()
        let peer = try CatalogPeer(socket: daemon.agentSocket)

        #expect(await peer.hello() == ServedCatalog.hello(catalog: daemon.kept.id))

        await daemon.end()
    }

    /// A client's own asks take ids below 1, as a window's heartbeat does: answered
    /// with the id they came with.
    @Test func aPingWithAnIdBelowOneIsAnsweredWithIt() async throws {
        let daemon = try ServedCatalog()
        let peer = try CatalogPeer(socket: daemon.agentSocket)

        _ = await peer.hello()

        let reply = await peer.ask(.ping(id: -1))

        #expect(reply?.id == -1)
        #expect(reply?.status == SessionExitStatus.done)

        await daemon.end()
    }

    /// The first line on the agent's socket is `hello` with a version: what else
    /// comes is refused, and the connection is closed.
    @Test(arguments: ["{\"ask\":\"list\",\"id\":1}", "{\"ask\":\"hello\"}", "not json"])
    func firstLineThatIsNoHelloWithAVersionIsRefusedAndTheConnectionClosed(line: String) async throws {
        let daemon = try ServedCatalog()
        let peer = try CatalogPeer(socket: daemon.agentSocket)

        peer.send(line: line)

        await waitUntil(timeout: .seconds(60)) { peer.hasEnded }

        #expect(peer.replies.map(\.status) == [SessionExitStatus.usage])
        #expect(peer.hasEnded)

        await daemon.end()
    }

    @Test func helloWithNoVersionInCommonIsAnsweredWithTheAgentsAndItsIdAndClosed() async throws {
        let daemon = try ServedCatalog()
        let peer = try CatalogPeer(socket: daemon.agentSocket)

        peer.send(line: "{\"ask\":\"hello\",\"id\":3,\"min_version\":9,\"version\":9}")

        await waitUntil(timeout: .seconds(60)) { peer.hasEnded }

        #expect(peer.replies.first?.status == SessionExitStatus.usage)
        #expect(peer.replies.first?.catalog == .current)
        #expect(peer.replies.first?.id == 3)
        #expect(peer.hasEnded)

        await daemon.end()
    }

    /// A Zutto of 0.1.4 or 0.1.5 speaks version 2 alone, which keeps no folders, and one
    /// from before 0.1.6 was out version 3, which counts each kind by itself: its `hello`
    /// is refused with the agent's versions, which it says as a newer Zutto's, and the
    /// connection closed.
    @Test(arguments: [2, 3]) func aHelloOfAnOlderVersionIsRefusedWithTheAgentsVersions(version: Int) async throws {
        let daemon = try ServedCatalog()
        let peer = try CatalogPeer(socket: daemon.agentSocket)

        peer.send(.hello(CatalogVersion(version: version, minVersion: version)))

        await waitUntil(timeout: .seconds(60)) { peer.hasEnded }

        #expect(peer.replies.first?.status == SessionExitStatus.usage)
        #expect(peer.replies.first?.catalog == CatalogVersion(version: 4, minVersion: 4))
        #expect(peer.hasEnded)

        await daemon.end()
    }

    /// The hand-over's `hello`, pinned to version 1, is answered with the agent's
    /// own versions, which an older Zutto takes for another version, and the
    /// connection is taken for `retire` and `ping` alone.
    @Test func theHandOversHelloIsAnsweredAndTakesOnlyRetireAndPing() async throws {
        let daemon = try ServedCatalog()
        let peer = try CatalogPeer(socket: daemon.agentSocket)

        peer.send(.handoverHello)

        await waitUntil(timeout: .seconds(60)) { !peer.replies.isEmpty || peer.hasEnded }

        #expect(peer.replies.first == ServedCatalog.hello(catalog: daemon.kept.id))
        #expect(peer.replies.first?.catalog == .current)

        var again = CatalogRequest.hello()

        again.id = 5

        #expect(await peer.ask(.subscribe(id: 1, since: 0))?.status == SessionExitStatus.usage)
        #expect(await peer.ask(.list(id: 2))?.status == SessionExitStatus.usage)
        #expect(await peer.ask(again)?.status == SessionExitStatus.usage)
        #expect(await peer.ask(.create(id: 6, CatalogWorkspace(id: CatalogSamples.workspaceID, number: 1)))?.status == SessionExitStatus.usage)
        #expect(await peer.ask(.split(id: 7, split: CatalogSamples.splitID, layout: nil))?.status == SessionExitStatus.usage)
        #expect(await peer.ask(.create(id: 8, folder: CatalogSamples.folder))?.status == SessionExitStatus.usage)
        #expect(await peer.ask(.ping(id: 3)) == .done(id: 3, revision: 0))
        #expect(daemon.kept.workspaces.isEmpty)
        #expect(daemon.kept.folders.isEmpty)

        // An agent that comes before this one is not handed the catalog: asked, not
        // refused.
        #expect(await peer.ask(.retire(id: 4, agent: 1))?.status == CatalogReply.notApplicableStatus)
        #expect(daemon.catalog.keeper.subscribers.isEmpty)
        #expect(!peer.hasEnded)

        await daemon.end()
    }

    /// A line nested far deeper than any layout, a thousand deep or as deep as a
    /// line may be long, is no request, and the connection goes on.
    @Test func aLineNestedFarIsRefusedAndTheNextIsAnswered() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let open = String(repeating: #"{"axis":"vertical","ratio":0.5,"second":{"session":"x"},"first":"#, count: 1000)
        let levels = DaemonLineReader.longLength / 2 - 64

        peer.send(line: #"{"ask":"split","id":1,"split":"5D000000-0000-4000-8000-0000000000D5","layout":"# + open + #"{"session":"y"}"# + String(repeating: "}", count: 1000) + "}")
        peer.send(line: #"{"ask":"split","id":2,"layout":"# + String(repeating: "[", count: levels) + String(repeating: "]", count: levels) + "}")

        #expect(await peer.ask(.ping(id: 3)) == .done(id: 3, revision: 0))
        #expect(peer.replies.map(\.status) == [nil, SessionExitStatus.usage, SessionExitStatus.usage, SessionExitStatus.done])

        await daemon.end()
    }

    @Test func helloThatIsSaidAgainIsAnsweredAgainWithItsId() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        var again = CatalogRequest.hello()

        again.id = 5

        var expected = ServedCatalog.hello(catalog: daemon.kept.id)

        expected.id = 5

        #expect(await peer.ask(again) == expected)

        await daemon.end()
    }

    /// Whoever connects and says nothing is let go of after a while.
    @Test func connectionThatSaysNoHelloInTimeIsClosed() async throws {
        let daemon = try ServedCatalog(limits: CatalogServingLimits(helloTime: .milliseconds(100)))
        let peer = try CatalogPeer(socket: daemon.agentSocket)

        await waitUntil(timeout: .seconds(60)) { peer.hasEnded }

        #expect(peer.hasEnded)
        #expect(peer.lines.isEmpty)

        await daemon.end()
    }

    /// A line before the hello has the per-build socket's limit; after it, one of
    /// up to 8 MiB is taken.
    @Test func longLineIsTakenAfterTheHelloAndRefusedBeforeIt() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        peer.send(line: Self.longPing(id: 1, bytes: DaemonLineReader.longLength))

        await waitUntil(timeout: .seconds(60)) { peer.replies.count == 2 || peer.hasEnded }

        #expect(peer.replies.last == .done(id: 1, revision: 0))

        let early = try CatalogPeer(socket: daemon.agentSocket)

        early.send(line: String(repeating: "a", count: DaemonLine.maxLength + 1))

        await waitUntil(timeout: .seconds(60)) { early.hasEnded }

        #expect(early.replies.map(\.status) == [SessionExitStatus.usage])

        await daemon.end()
    }

    @Test func lineOverEightMiBAfterTheHelloIsRefusedAndTheConnectionClosed() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        peer.send(line: Self.longPing(id: 1, bytes: DaemonLineReader.longLength + 1))

        await waitUntil(timeout: .seconds(60)) { peer.hasEnded }

        #expect(peer.replies.map(\.status) == [nil, SessionExitStatus.usage])
        #expect(peer.hasEnded)

        await daemon.end()
    }
}
