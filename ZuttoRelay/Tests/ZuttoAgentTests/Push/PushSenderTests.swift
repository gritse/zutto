//
//  PushSenderTests.swift
//  ZuttoAgentTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport

/// One try over HTTP, against a server the test plays.
struct PushSenderTests {
    private static func run(_ replies: PushServer.Reply, limit: TimeInterval = 20, _ body: (PushSender, PushServer) async throws -> Void) async throws {
        let server = try PushServer(replies)

        defer {
            server.close()
        }

        try await body(PushSender(limit: limit), server)
    }

    @Test func requestIsWhatTheServerTakes() async throws {
        try await Self.run(.answer(201)) { sender, server in
            let message = PushMessage.sample(for: server.endpoint)

            #expect(await sender.send(message) == .taken)

            let request = try #require(server.requests.first)

            #expect(server.requests.count == 1)
            #expect(request.line == "POST /v1/push HTTP/1.1")
            #expect(request.body == message.body)
            #expect(request.headers["authorization"] == "Bearer \(PushMessage.sampleAddress)")
            #expect(request.headers["content-type"] == "application/octet-stream")
            #expect(request.headers["content-length"] == "2162")
            #expect(request.headers["ttl"] == "14400")
            #expect(request.headers["topic"] == message.topic)
        }
    }

    /// Nothing about the person or their machine goes along.
    @Test func requestSaysNothingOfTheMachine() async throws {
        try await Self.run(.answer(201)) { sender, server in
            #expect(await sender.send(.sample(for: server.endpoint)) == .taken)

            let headers = try #require(server.requests.first).headers

            #expect(headers["user-agent"] == "Zutto")
            #expect(headers["accept-language"] == "en")
            #expect(headers["cookie"] == nil)
        }
    }

    @Test func problemIsReadFromTheAnswer() async throws {
        try await Self.run(.problem(429, "too_many", headers: ["Retry-After": "90"])) { sender, server in
            #expect(await sender.send(.sample(for: server.endpoint)) == .later(after: 90, why: "429 too_many"))
        }

        try await Self.run(.problem(410, "removed")) { sender, server in
            #expect(await sender.send(.sample(for: server.endpoint)) == .removed)
        }
    }

    /// Where a message goes is the phone's word, and the address in it is for that server
    /// alone.
    @Test(arguments: [301, 302, 307, 308])
    func redirectIsNotFollowed(status: Int) async throws {
        let elsewhere = try PushServer(.answer(201))

        defer {
            elsewhere.close()
        }

        try await Self.run(.answer(status, headers: ["Location": elsewhere.endpoint.absoluteString])) { sender, server in
            #expect(await sender.send(.sample(for: server.endpoint)) == .later(after: nil, why: "\(status), which is not the server's own answer"))
            #expect(elsewhere.requests.isEmpty)
        }
    }

    /// The system counts the header among its own. A server that asks for a login still gets
    /// the one it was sent and no other, however often the system asks.
    @Test func loginThatIsAskedForIsNotGiven() async throws {
        try await Self.run(.answer(401, headers: ["WWW-Authenticate": "Basic realm=\"x\""])) { sender, server in
            #expect(await sender.send(.sample(for: server.endpoint)) == .later(after: nil, why: "401, which is not the server's own answer"))
            #expect(Set(server.requests.map { $0.headers["authorization"] }) == ["Bearer \(PushMessage.sampleAddress)"])
        }
    }

    @Test func cookieIsNotKept() async throws {
        try await Self.run(.answer(201, headers: ["Set-Cookie": "a=b; Path=/"])) { sender, server in
            #expect(await sender.send(.sample(for: server.endpoint)) == .taken)
            #expect(await sender.send(.sample(for: server.endpoint)) == .taken)
            #expect(server.requests.map { $0.headers["cookie"] } == [nil, nil])
        }
    }

    // MARK: What goes wrong

    /// Neither the words for the log nor anything else of an answer has the address in it.
    private static func expectLater(_ answer: PushAnswer) {
        guard case .later(nil, let why) = answer else {
            Issue.record("\(answer)")

            return
        }

        #expect(!why.contains(PushMessage.sampleAddress), "\(why)")
    }

    @Test func serverThatIsNotThereIsWorthAnotherTry() async throws {
        let server = try PushServer(.answer(201))

        server.close()
        await Self.expectLater(PushSender().send(.sample(for: server.endpoint)))
    }

    @Test func serverThatHangsUpIsWorthAnotherTry() async throws {
        try await Self.run(.hangUp) { sender, server in
            await Self.expectLater(sender.send(.sample(for: server.endpoint)))
        }
    }

    @Test func serverThatSaysNothingIsGivenUp() async throws {
        try await Self.run(.nothing, limit: 1) { sender, server in
            await Self.expectLater(sender.send(.sample(for: server.endpoint)))
        }
    }

    /// A byte now and then keeps nobody waiting: a try has a limit of its own.
    @Test func serverThatDripsIsGivenUp() async throws {
        try await Self.run(.dripping, limit: 1) { sender, server in
            let began = ContinuousClock.now

            #expect(await sender.send(.sample(for: server.endpoint)) == .later(after: nil, why: "404, which is not the server's own answer"))
            #expect(ContinuousClock.now - began < .seconds(15))
        }
    }

    /// An answer without an end is not read to it, and is not taken for a problem.
    @Test func endlessAnswerIsCutShort() async throws {
        try await Self.run(.endless) { sender, server in
            #expect(await sender.send(.sample(for: server.endpoint)) == .later(after: nil, why: "404, which is not the server's own answer"))
        }
    }

    @Test func cancelledTryIsBrokenOff() async throws {
        try await Self.run(.nothing) { sender, server in
            let sending = Task { await sender.send(.sample(for: server.endpoint)) }

            while server.requests.isEmpty {
                try await Task.sleep(for: .milliseconds(5))
            }

            sending.cancel()
            await Self.expectLater(sending.value)
        }
    }

    /// Cancelled before it began, a try still has an answer.
    @Test func tryOfACancelledTaskEnds() async throws {
        try await Self.run(.nothing) { sender, server in
            for _ in 0..<50 {
                let sending = Task { await sender.send(.sample(for: server.endpoint)) }

                sending.cancel()
                await Self.expectLater(sending.value)
            }
        }
    }

    @Test func manyGoAtOnce() async throws {
        try await Self.run(.answer(201)) { sender, server in
            let taken = await withTaskGroup(of: PushAnswer.self) { group in
                for _ in 0..<40 {
                    group.addTask { await sender.send(.sample(for: server.endpoint)) }
                }

                return await group.reduce(into: 0) { $0 += $1 == .taken ? 1 : 0 }
            }

            #expect(taken == 40)
            #expect(server.requests.count == 40)
        }
    }
}
