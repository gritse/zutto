//
//  PushServerAnswerTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine

/// What a response is taken for: only the server's own words count.
struct PushServerAnswerTests {
    private static let problem = "application/problem+json"

    private static func answer(_ status: Int, _ body: String = "", type: String? = problem, retryAfter: String? = nil) -> PushServerAnswer {
        PushServerAnswer(status: status, contentType: type, retryAfter: retryAfter, body: Data(body.utf8))
    }

    private static func code(_ code: String) -> String {
        #"{"code":""# + code + #"","status":1,"title":"No"}"#
    }

    @Test(arguments: [
        (400, "invalid", PushServerAnswer.mistake("invalid")),
        (400, "unknown_app", .mistake("unknown_app")),
        (401, "wrong_secret", .wrongSecret),
        (404, "no_such_path", .unavailable(after: nil)),
        (405, "no_such_method", .mistake("no_such_method")),
        (409, "address_taken", .addressTaken),
        (413, "too_large", .mistake("too_large")),
        (415, "wrong_content_type", .mistake("wrong_content_type")),
        (429, "too_many", .tooMany(after: 60)),
        (500, "internal", .unavailable(after: nil)),
        (503, "unavailable", .unavailable(after: nil)),
    ])
    func everyCodeOfTheServersIsKnown(status: Int, code: String, answer: PushServerAnswer) {
        #expect(Self.answer(status, Self.code(code)) == answer)
        #expect(Self.answer(status, Self.code(code), type: Self.problem + "; charset=utf-8") == answer)

        // The same status without the server's word is somebody else's answer.
        #expect(Self.answer(status, Self.code(code), type: "application/json") == .noAnswer)
        #expect(Self.answer(status, Self.code("another")) == .noAnswer)
        #expect(Self.answer(status) == .noAnswer)
        #expect(Self.answer(status == 400 ? 401 : 400, Self.code(code)) == .noAnswer)
    }

    /// What stands in front of the server answers by itself where it does not let a request
    /// through.
    @Test(arguments: [301, 302, 400, 401, 403, 404, 408, 413, 429, 500, 502, 503, 504])
    func theEdgesOwnAnswersAreNone(status: Int) {
        #expect(Self.answer(status, "<html><h1>\(status)</h1></html>", type: "text/html") == .noAnswer)
        #expect(Self.answer(status, "404 page not found\n", type: "text/plain; charset=utf-8") == .noAnswer)
        #expect(Self.answer(status, type: nil) == .noAnswer)
        #expect(Self.answer(status, type: nil, retryAfter: "120") == .noAnswer)
    }

    /// The answers for whoever sends messages mean nothing here.
    @Test func theAnswersForAMachineAreNone() {
        #expect(Self.answer(404, Self.code("unknown_address")) == .noAnswer)
        #expect(Self.answer(410, Self.code("removed")) == .noAnswer)
        #expect(Self.answer(502, Self.code("service_refused")) == .noAnswer)
        #expect(Self.answer(201) == .noAnswer)
    }

    @Test func whatWasStoredSaysWhenToTellItAgain() {
        #expect(Self.answer(200, #"{"refresh_after":86400}"#, type: "application/json") == .stored(refreshAfter: 86_400))
        #expect(Self.answer(200, #"{"refresh_after":0,"later":true}"#, type: "application/json") == .stored(refreshAfter: 3_600))
        #expect(Self.answer(200, #"{"refresh_after":\#(Int.max)}"#, type: "application/json") == .stored(refreshAfter: 2_592_000))
        #expect(Self.answer(204, type: nil) == .ended)
    }

    /// A network that wants a login first answers everything, and well.
    @Test(arguments: ["", "<html>Welcome to the hotel</html>", "{}", #"{"refresh_after":"soon"}"#])
    func aGoodAnswerOfSomebodyElseIsNone(body: String) {
        #expect(Self.answer(200, body, type: "text/html") == .noAnswer)
    }

    @Test(arguments: [
        ("30", 30), (" 30 ", 30), ("0", 1), ("-5", 60), ("Wed, 30 Dec 2026 08:00:00 GMT", 60), ("", 60), ("999999999999", 86_400),
    ])
    func theTimeToWaitIsInSeconds(header: String, seconds: Int) {
        #expect(Self.answer(429, Self.code("too_many"), retryAfter: header) == .tooMany(after: seconds))
    }

    @Test func aServerThatCannotNowMaySayWhen() {
        #expect(Self.answer(503, Self.code("unavailable"), retryAfter: "7") == .unavailable(after: 7))
    }
}
