//
//  PushServerTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine
import ZuttoPush

/// The client of the push server, over a network that is played: what it sends, and what it
/// makes of what comes back.
struct PushServerTests {
    private static let device = PushShared.Device(id: UUID(uuidString: "7C9E6679-7425-40DE-944B-E07FC1F90AE7")!, secret: PushSecret(Data(repeating: 7, count: 32))!)
    private static let machine = PushShared.Machine(machine: "m", name: "Studio", reached: "as before", address: PushSecret(Data(repeating: 9, count: 32))!, keys: PushKeys())
    private static let registration = PushRegistration(app: PushApp(identifier: "com.secfolder.Zutto", environment: .production), token: "ab01", machines: [machine])

    private static func server(_ root: URL) -> PushServer {
        PushServer(root: root, protocols: [PlayedNetwork.self])
    }

    private static func problem(_ status: Int, _ code: String, retryAfter: String? = nil) -> PlayedNetwork.Answer {
        var headers = ["Content-Type": "application/problem+json"]

        headers["Retry-After"] = retryAfter

        return .response(status, headers: headers, body: #"{"code":""# + code + #""}"#)
    }

    @Test func aRegistrationIsPutWithItsSecretInAHeader() async throws {
        let root = PlayedNetwork.host(answering: .response(200, headers: ["Content-Type": "application/json"], body: #"{"refresh_after":86400}"#))

        #expect(await Self.server(root).register(Self.registration, as: Self.device) == .stored(refreshAfter: 86_400))

        let seen = try #require(PlayedNetwork.seen(at: root).first)

        #expect(seen.method == "PUT")
        #expect(seen.url.path() == "/v1/devices/7C9E6679-7425-40DE-944B-E07FC1F90AE7")
        #expect(seen.url.query() == nil)
        #expect(seen.headers["Authorization"] == "Bearer BwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwc")
        #expect(seen.headers["Content-Type"] == "application/json")
        #expect(seen.headers["User-Agent"] == "Zutto")
        #expect(seen.headers["Accept-Language"] == "en")
        #expect(seen.headers["Cookie"] == nil)
        #expect(seen.body == #"{"app":"com.secfolder.Zutto","environment":"production","service":"apns","# +
            #""subscriptions":[{"address":"CQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQk","id":"\#(Self.machine.phone.uuidString)"}],"target":"ab01"}"#)
    }

    @Test func anEndIsADelete() async throws {
        let root = PlayedNetwork.host(answering: .response(204))

        #expect(await Self.server(root).end(Self.device) == .ended)

        let seen = try #require(PlayedNetwork.seen(at: root).first)

        #expect(seen.method == "DELETE")
        #expect(seen.url.path() == "/v1/devices/7C9E6679-7425-40DE-944B-E07FC1F90AE7")
        #expect(seen.headers["Authorization"] == "Bearer BwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwc")
        #expect(seen.body.isEmpty)
    }

    @Test(arguments: [
        (400, "invalid", nil, PushServerAnswer.mistake("invalid")),
        (400, "unknown_app", nil, .mistake("unknown_app")),
        (401, "wrong_secret", nil, .wrongSecret),
        (404, "no_such_path", nil, .unavailable(after: nil)),
        (405, "no_such_method", nil, .mistake("no_such_method")),
        (409, "address_taken", nil, .addressTaken),
        (413, "too_large", nil, .mistake("too_large")),
        (415, "wrong_content_type", nil, .mistake("wrong_content_type")),
        (429, "too_many", "30", .tooMany(after: 30)),
        (500, "internal", nil, .unavailable(after: nil)),
        (503, "unavailable", "12", .unavailable(after: 12)),
    ] as [(Int, String, String?, PushServerAnswer)])
    func everyAnswerOfTheServersArrives(status: Int, code: String, retryAfter: String?, answer: PushServerAnswer) async {
        let root = PlayedNetwork.host(answering: Self.problem(status, code, retryAfter: retryAfter))

        #expect(await Self.server(root).register(Self.registration, as: Self.device) == answer)
    }

    /// The edge in front of the server refuses by itself.
    @Test(arguments: [403, 404])
    func theEdgesOwnAnswerIsNone(status: Int) async {
        let root = PlayedNetwork.host(answering: .response(status, headers: ["Content-Type": "text/plain; charset=utf-8"], body: "\(status) page not found\n"))

        #expect(await Self.server(root).register(Self.registration, as: Self.device) == .noAnswer)
        #expect(await Self.server(root).end(Self.device) == .noAnswer)
    }

    @Test(arguments: [URLError.Code.notConnectedToInternet, .timedOut, .cannotFindHost, .networkConnectionLost, .serverCertificateUntrusted])
    func withoutAnAnswerThereIsNone(code: URLError.Code) async {
        let root = PlayedNetwork.host(answering: .failure(code))

        #expect(await Self.server(root).register(Self.registration, as: Self.device) == .noAnswer)
        #expect(PlayedNetwork.seen(at: root).count == 1)
    }

    /// Nothing of an answer is kept on the phone. The system keeps none of a `PUT` by itself,
    /// so no test over a connection would show it: the session is made without a place for it.
    @Test func nothingIsKeptOfAnAnswer() {
        let configuration = PushServer.configuration

        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
    }
}
