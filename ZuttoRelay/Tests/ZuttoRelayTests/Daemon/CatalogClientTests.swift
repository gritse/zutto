//
//  CatalogClientTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What an app says of itself, as it is read when something in it is not what it should be:
/// that alone is gone, and the line is read all the same, with its `id` to answer to.
struct CatalogClientTests {
    private static let usual = CatalogClient(
        app: "A",
        kind: "mac",
        facts: ["idle": .secondsAgo(12), "front": .flag(true)],
        visible: ["S"],
        heard: CatalogClient.Heard(now: "r-2", input: "r-1"),
        away: "sleep"
    )

    /// A line with these in place of the usual fields, each JSON or `nil` for one that is
    /// left out.
    private static func read(app: String? = #""A""#, kind: String? = #""mac""#, facts: String? = #"{"front":true,"idle":12}"#, visible: String? = #"["S"]"#, heard: String? = #"{"input":"r-1","now":"r-2"}"#, away: String? = #""sleep""#) -> CatalogRequest? {
        let fields = [("app", app), ("kind", kind), ("facts", facts), ("visible", visible), ("heard", heard), ("away", away)]
            .compactMap { name, value in value.map { "\"\(name)\":\($0)" } }

        return CatalogSamples.read(CatalogRequest.self, #"{"ask":"client","id":7,"client":{\#(fields.joined(separator: ","))}}"#)
    }

    /// The usual one, changed.
    private static func usual(_ change: (inout CatalogClient) -> Void) -> CatalogRequest {
        var client = usual

        change(&client)

        return .client(id: 7, client)
    }

    /// Something of every other type, and nothing.
    private static let noText = ["1", "1.5", "true", "null", "[]", "{}", #"["A"]"#, nil]

    @Test func whatIsRightIsRead() {
        #expect(Self.read() == Self.usual { _ in })
    }

    @Test(arguments: noText)
    func wrongTextCostsItself(value: String?) {
        #expect(Self.read(app: value) == Self.usual { $0.app = nil })
        #expect(Self.read(kind: value) == Self.usual { $0.kind = nil })
        #expect(Self.read(away: value) == Self.usual { $0.away = nil })
    }

    /// A word that is not known is the agent's to take for one that is.
    @Test func unknownWordsAreRead() {
        #expect(Self.read(kind: #""toaster""#) == Self.usual { $0.kind = "toaster" })
        #expect(Self.read(away: #""lunch""#) == Self.usual { $0.away = "lunch" })
    }

    @Test(arguments: ["1", "true", "null", "[]", #""idle""#, #"[{"idle":1}]"#, nil])
    func factsThatAreNoObjectAreNone(value: String?) {
        #expect(Self.read(facts: value) == Self.usual { $0.facts = [:] })
    }

    /// Each fact by itself: a number is whole and from 0 to a day.
    @Test(arguments: ["1.5", #""12""#, "null", "[]", "{}", "[1]", #"{"a":1}"#, "-1", "86401", "1e30", "-1e30", "99999999999999999999"])
    func wrongFactCostsItself(value: String) {
        #expect(Self.read(facts: #"{"front":true,"idle":\#(value),"other":3}"#) == Self.usual { $0.facts = ["front": .flag(true), "other": .secondsAgo(3)] })
    }

    /// The two types are never taken for each other: 1 is no `true`, and `true` no second.
    @Test func numberIsNoFlag() {
        #expect(Self.read(facts: #"{"a":0,"b":1,"c":false,"d":true,"e":86400}"#) == Self.usual {
            $0.facts = ["a": .secondsAgo(0), "b": .secondsAgo(1), "c": .flag(false), "d": .flag(true), "e": .secondsAgo(86_400)]
        })
    }

    @Test func namesOfFactsHaveALimit() {
        let longest = String(repeating: "n", count: 32)

        #expect(Self.read(facts: #"{"":true,"\#(longest)":true,"\#(longest)n":true}"#) == Self.usual { $0.facts = [longest: .flag(true)] })
        // Bytes, and not characters.
        #expect(Self.read(facts: #"{"\#(String(repeating: "é", count: 17))":true}"#) == Self.usual { $0.facts = [:] })
    }

    /// The first sixty-four by their names, whatever order they came in, and only of those that can
    /// be read.
    @Test func factsHaveALimit() {
        let names = (10..<90).map { "f\($0)" }
        let facts = (["\"f0\":null"] + names.reversed().map { "\"\($0)\":true" }).joined(separator: ",")

        #expect(Self.read(facts: "{\(facts)}") == Self.usual { client in
            client.facts = Dictionary(uniqueKeysWithValues: names.prefix(64).map { ($0, .flag(true)) })
        })
    }

    @Test(arguments: ["1", "true", "null", #""S""#, #"{"S":true}"#, "[]", nil])
    func visibleThatIsNoListIsEmpty(value: String?) {
        #expect(Self.read(visible: value) == Self.usual { $0.visible = [] })
    }

    @Test func wrongIDCostsItself() {
        #expect(Self.read(visible: #"["S",1,null,true,[],["T"],{},"U"]"#) == Self.usual { $0.visible = ["S", "U"] })
    }

    /// An id that is too long costs itself, by its bytes.
    @Test func idHasALimit() {
        let longest = String(repeating: "i", count: 64)

        #expect(Self.read(visible: "[\"\(longest)i\",\"\(longest)\",\"\(String(repeating: "é", count: 33))\"]") == Self.usual { $0.visible = [longest] })
    }

    @Test func visibleHasALimit() {
        let ids = (0..<70).map { "S\($0)" }

        #expect(Self.read(visible: "[\(ids.map { "\"\($0)\"" }.joined(separator: ","))]") == Self.usual { $0.visible = Array(ids.prefix(64)) })
    }

    /// Without its marks an app had heard nothing, whatever else it says.
    @Test(arguments: ["1", "true", "null", #""r-2""#, #"["r-2"]"#, "{}", #"{"later":"r-3"}"#, nil])
    func heardThatIsNoObjectIsNothing(value: String?) {
        #expect(Self.read(heard: value) == Self.usual { $0.heard = CatalogClient.Heard() })
    }

    @Test(arguments: ["1", "1.5", "true", "null", "[]", "{}", #"["r-2"]"#])
    func wrongMarkCostsItself(value: String) {
        #expect(Self.read(heard: #"{"input":"r-1","now":\#(value)}"#) == Self.usual { $0.heard.now = nil })
        #expect(Self.read(heard: #"{"input":\#(value),"now":"r-2"}"#) == Self.usual { $0.heard.input = nil })
        #expect(Self.read(heard: #"{"now":"r-2"}"#) == Self.usual { $0.heard.input = nil })
    }

    /// Any text is one: what is in it is the agent's alone.
    @Test func markHasALimit() {
        let longest = String(repeating: "m", count: 64)

        #expect(Self.read(heard: #"{"input":"\#(longest)m","now":"\#(longest)"}"#) == Self.usual { $0.heard = CatalogClient.Heard(now: longest) })
    }

    /// Something that is no object at all says nothing, and has its `id` all the same.
    @Test(arguments: ["1", "true", #""mac""#, "[]", #"[{"app":"A"}]"#])
    func clientThatIsNoObjectSaysNothing(value: String) {
        #expect(CatalogSamples.read(CatalogRequest.self, #"{"ask":"client","id":7,"client":\#(value)}"#) == .client(id: 7, CatalogClient()))
    }

    @Test(arguments: [#"{"ask":"client","id":7}"#, #"{"ask":"client","id":7,"client":null}"#])
    func clientCanBeMissing(line: String) {
        #expect(CatalogSamples.read(CatalogRequest.self, line) == CatalogRequest(ask: "client", id: 7))
    }

    /// Fields a later app adds are skipped.
    @Test func unknownFieldsAreSkipped() {
        let line = #"{"ask":"client","id":7,"client":{"app":"A","away":"sleep","facts":{"front":true,"idle":12},"heard":{"input":"r-1","now":"r-2"},"kind":"mac","mood":{"a":[1]},"visible":["S"]}}"#

        #expect(CatalogSamples.read(CatalogRequest.self, line) == Self.usual { _ in })
    }

    /// All of it at its limits is a line an agent takes.
    @Test func longestIsReadAgain() {
        let client = CatalogClient(
            app: CatalogSamples.sessionID,
            kind: String(repeating: "k", count: 32),
            facts: Dictionary(uniqueKeysWithValues: (10..<26).map { ("\($0)" + String(repeating: "n", count: 30), .secondsAgo(86_400)) }),
            visible: Array(repeating: CatalogSamples.sessionID, count: 64),
            heard: CatalogClient.Heard(now: String(repeating: "m", count: 64), input: String(repeating: "m", count: 64)),
            away: "quit"
        )
        let line = DaemonLine.encoded(CatalogRequest.client(id: 0, client))

        #expect(line.count < DaemonLine.maxLength)
        #expect(DaemonLine.decoded(CatalogRequest.self, from: line.dropLast()) == .client(id: 0, client))
    }
}
