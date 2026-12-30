//
//  RealPushServerTests.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoEngine
import ZuttoPush

/// The client of the push server over a real connection, to a web server of the test's own:
/// what the system would do by itself with a cookie, a redirect or a login that is asked for.
/// What each answer means is tested without one (`PushServerTests`).
@Suite(.timeLimit(.minutes(1)))
struct RealPushServerTests {
    private static let device = PushShared.Device(id: UUID(), secret: .random())
    private static let registration = PushRegistration(app: PushApp(identifier: "com.secfolder.Zutto", environment: .production), token: "ab01", machines: [])
    private static let stored = TestWebServer.Answer(status: 200, headers: ["Content-Type": "application/json"], body: #"{"refresh_after":86400}"#)

    @Test func aRegistrationArrivesWithItsSecret() async throws {
        let web = try TestWebServer(Self.stored)

        defer {
            web.close()
        }

        #expect(await PushServer(root: web.root).register(Self.registration, as: Self.device) == .stored(refreshAfter: 86_400))

        let request = try #require(web.requests.first)

        #expect(request.line == "PUT /v1/devices/\(Self.device.id.uuidString) HTTP/1.1")
        #expect(request.headers["authorization"] == "Bearer \(Self.device.secret.text)")
        #expect(request.headers["user-agent"] == "Zutto")
        #expect(request.headers["accept-language"] == "en")
    }

    /// A cookie would tell the server, or whoever is in front of it, two requests of one phone
    /// from those of others.
    @Test func aCookieIsNotSentBack() async throws {
        var answer = Self.stored

        answer.headers["Set-Cookie"] = "who=you; Path=/; Max-Age=3600"

        let web = try TestWebServer(answer)
        let server = PushServer(root: web.root)

        defer {
            web.close()
        }

        #expect(await server.register(Self.registration, as: Self.device) == .stored(refreshAfter: 86_400))
        #expect(await server.register(Self.registration, as: Self.device) == .stored(refreshAfter: 86_400))
        #expect(await PushServer(root: web.root).register(Self.registration, as: Self.device) == .stored(refreshAfter: 86_400))

        #expect(web.requests.count == 3)
        #expect(web.requests.allSatisfy { $0.headers["cookie"] == nil })
    }

    /// The secret goes to no other host, whichever kind of redirect says so.
    @Test(arguments: [301, 302, 303, 307, 308])
    func aRedirectIsNotFollowed(status: Int) async throws {
        let other = try TestWebServer(Self.stored)
        let web = try TestWebServer(TestWebServer.Answer(status: status, headers: ["Location": other.root.appending(path: "v1/elsewhere").absoluteString]))

        defer {
            other.close()
            web.close()
        }

        #expect(await PushServer(root: web.root).register(Self.registration, as: Self.device) == .noAnswer)
        #expect(await PushServer(root: web.root).end(Self.device) == .noAnswer)
        #expect(web.requests.count == 2)
        #expect(other.requests.isEmpty)
    }

    /// The server's own refusal is no question for a password.
    @Test func aRefusalIsNotAskedAgain() async throws {
        let web = try TestWebServer(TestWebServer.Answer(
            status: 401,
            headers: ["Content-Type": "application/problem+json", "WWW-Authenticate": "Bearer"],
            body: #"{"code":"wrong_secret"}"#
        ))

        defer {
            web.close()
        }

        #expect(await PushServer(root: web.root).register(Self.registration, as: Self.device) == .wrongSecret)
        #expect(web.requests.count == 1)
    }

    @Test func aServerThatIsNotThereIsNoAnswer() async throws {
        let web = try TestWebServer(Self.stored)

        web.close()

        #expect(await PushServer(root: web.root).register(Self.registration, as: Self.device) == .noAnswer)
    }
}
#endif
