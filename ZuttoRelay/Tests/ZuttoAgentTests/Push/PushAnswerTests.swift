//
//  PushAnswerTests.swift
//  ZuttoAgentTests
//

import Foundation
import Testing
@testable import ZuttoAgent

/// What an answer of the server means, and that nobody else's answer means anything.
struct PushAnswerTests {
    private static func answer(_ status: Int, _ code: String?, retryAfter: String? = nil, type: String? = "application/problem+json") -> PushAnswer {
        PushAnswer(status: status, contentType: type, retryAfter: retryAfter, body: Data((code.map { #"{"code":"\#($0)"}"# } ?? "").utf8))
    }

    @Test(arguments: [
        (201, nil, PushAnswer.taken),
        (404, "unknown_address", .unknownAddress),
        (410, "removed", .removed),
        (400, "invalid", .refused("invalid")),
        (405, "no_such_method", .refused("no_such_method")),
        (413, "too_large", .refused("too_large")),
        (415, "wrong_content_type", .refused("wrong_content_type")),
        (404, "no_such_path", .later(after: nil, why: "404 no_such_path")),
        (429, "too_many", .later(after: 60, why: "429 too_many")),
        (500, "internal", .later(after: nil, why: "500 internal")),
        (502, "service_refused", .later(after: nil, why: "502 service_refused")),
        (503, "unavailable", .later(after: 60, why: "503 unavailable")),
    ] as [(Int, String?, PushAnswer)])
    func serversAnswersMeanWhatTheySay(status: Int, code: String?, answer: PushAnswer) {
        #expect(Self.answer(status, code, retryAfter: "60") == answer)
    }

    /// The edge in front of the server has a 404 and a 403 of its own, and a page may stand
    /// anywhere: no phone is forgotten for one, and no message given up.
    @Test(arguments: [
        (404, nil, "text/html"), (404, "unknown_address", "application/json"), (404, "unknown_address", nil), (410, nil, "application/problem+json"),
        (410, "removed", "text/plain"), (403, nil, "text/plain"), (400, nil, nil), (200, nil, nil), (302, nil, nil), (502, nil, "text/html"),
    ] as [(Int, String?, String?)])
    func answersOfAnybodyElseAreWorthAnotherTry(status: Int, code: String?, type: String?) {
        #expect(Self.answer(status, code, type: type) == .later(after: nil, why: "\(status), which is not the server's own answer"))
    }

    /// A code counts with the status it belongs to alone.
    @Test(arguments: [(404, "removed"), (410, "unknown_address"), (500, "removed"), (400, "unknown_address"), (410, "gone")])
    func codeWithAnotherStatusIsNoAnswer(status: Int, code: String) {
        #expect(Self.answer(status, code) == .later(after: nil, why: "\(status) \(code)"))
    }

    @Test func typeOfAProblemCanHaveMoreBehindIt() {
        #expect(Self.answer(410, "removed", type: "Application/Problem+JSON; charset=utf-8") == .removed)
    }

    /// What ends in the log is a word, whatever a server writes there.
    @Test(arguments: ["", "Removed", "a b", "a\\nb", String(repeating: "a", count: 41)])
    func codeThatIsNoWordIsNone(code: String) {
        #expect(Self.answer(410, code) == .later(after: nil, why: "410, which is not the server's own answer"))
    }

    @Test(arguments: [("0", 0), (" 7 ", 7), ("-1", nil), ("soon", nil), ("Wed, 30 Dec 2026 07:28:00 GMT", nil), (nil, nil)] as [(String?, Int?)])
    func waitIsReadInSeconds(header: String?, seconds: Int?) {
        #expect(Self.answer(429, "too_many", retryAfter: header) == .later(after: seconds, why: "429 too_many"))
    }
}
