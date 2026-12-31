//
//  CatalogPushRulesTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The rules a phone hands over, as they are read when something in them is not what it should
/// be: that alone is left out, and the phone is taken all the same.
struct CatalogPushRulesTests {
    private typealias Rules = CatalogPushRules

    /// The rules of a `push_subscribe` with this JSON as them.
    private static func read(_ rules: String) -> CatalogPushRules? {
        let request = CatalogSamples.read(CatalogRequest.self, #"{"ask":"push_subscribe","id":1,"push":{"phone":"P","rules":\#(rules),"states":["done"]}}"#)

        // Whatever they are, the rest is there.
        #expect(request?.id == 1)
        #expect(request?.push?.phone == "P")
        #expect(request?.push?.states == ["done"])

        return request?.push?.rules
    }

    private static let usual = """
        {"apps":{"iphone":{"active":[{"front":true}],"gone":20,"silent":60},\
        "mac":{"active":[{"idle":120}],"gone":20,"silent":150}},\
        "settle":10,\
        "states":{"blocked":{"seen":{},"wait":10,"while":{"iphone":"hold_visible","mac":"hold"}},\
        "done":{"seen":{"iphone":"visible","mac":"input"},"wait":10,"while":{"iphone":"hold_visible","mac":"hold"}},\
        "error":{"seen":{},"wait":10,"while":{"iphone":"hold_visible","mac":"hold"}}}}
        """

    @Test func usualRulesAreReadAndWrittenAsDocumented() {
        #expect(CatalogSamples.line(Rules.usual) == Self.usual)
        #expect(Self.read(Self.usual) == Rules.usual)
        #expect(Rules.usual.fits)
    }

    /// With their address, their keys and the usual rules a phone's line is one of any length.
    @Test func rulesArePartOfWhatAPhoneHandsOver() {
        let push = CatalogPush(phone: "P", states: ["done"], rules: Rules(settle: 5))

        #expect(CatalogSamples.line(CatalogRequest.pushSubscribe(id: 1, push)) == #"{"ask":"push_subscribe","id":1,"push":{"phone":"P","rules":{"settle":5},"states":["done"]}}"#)
        #expect(CatalogSamples.line(CatalogRequest.pushSubscribe(id: 1, CatalogPush(phone: "P"))) == #"{"ask":"push_subscribe","id":1,"push":{"phone":"P"}}"#)
    }

    @Test(arguments: ["1", "true", #""usual""#, "[]", "{}", #"[{"settle":5}]"#, #"{"later":{"a":[1]}}"#])
    func rulesThatSayNothingAreLeftOut(value: String) {
        #expect(Self.read(value) == Rules())
    }

    @Test func rulesCanBeMissing() {
        #expect(Self.read("null") == nil)
    }

    /// Each part by itself, with the others beside it.
    @Test(arguments: ["1.5", "true", #""5""#, "[]", "{}", "null", "1e30"])
    func numberThatIsNoneIsLeftOut(value: String) {
        let read = Self.read(#"{"apps":{"mac":{"active":[],"gone":\#(value),"silent":\#(value)}},"settle":\#(value),"states":{"done":{"wait":\#(value),"while":{"mac":"drop"}}}}"#)

        #expect(read == Rules(apps: ["mac": Rules.App(active: [])], states: ["done": Rules.State(whileActive: ["mac": .drop])]))
    }

    /// One outside its limits is read as it is, and the agent moves it.
    @Test func numbersOutsideTheirLimitsAreRead() {
        #expect(Self.read(#"{"apps":{"mac":{"active":[{"idle":-5}],"gone":99999,"silent":0}},"settle":-1}"#) == Rules(
            apps: ["mac": Rules.App(active: [["idle": .within(-5)]], silent: 0, gone: 99_999)],
            settle: -1
        ))
    }

    @Test(arguments: ["1", "true", #""mac""#, "[]", "null"])
    func partsThatAreNoObjectAreLeftOut(value: String) {
        #expect(Self.read(#"{"apps":\#(value),"settle":5,"states":\#(value)}"#) == Rules(settle: 5))
        #expect(Self.read(#"{"apps":{"ipad":{"gone":1},"mac":\#(value)}}"#)?.apps?["ipad"] == Rules.App(gone: 1))
        #expect(Self.read(#"{"states":{"done":\#(value),"error":{"wait":1}}}"#)?.states?["error"] == Rules.State(wait: 1))
        #expect(Self.read(#"{"states":{"done":{"seen":\#(value),"wait":1,"while":\#(value)}}}"#) == Rules(states: ["done": Rules.State(wait: 1)]))
    }

    @Test func wrongWordCostsItself() {
        let read = Self.read(#"{"states":{"done":{"seen":{"iphone":[],"mac":"input"},"while":{"iphone":"hold","ipad":3,"mac":null}}}}"#)

        #expect(read == Rules(states: ["done": Rules.State(whileActive: ["iphone": .hold], seen: ["mac": .input])]))
    }

    /// A word that is not known stays what it is, so that it is written down and there for an
    /// agent that knows it.
    @Test func unknownWordIsKept() throws {
        let json = #"{"states":{"done":{"seen":{"mac":"glance"},"while":{"mac":"whisper"}}}}"#
        let read = try #require(Self.read(json))

        #expect(read.states?["done"]?.whileActive == ["mac": "whisper"])
        #expect(read.states?["done"]?.seen == ["mac": "glance"])
        #expect(CatalogSamples.line(read) == json)
    }

    // MARK: Conditions

    @Test func conditionsAreOnAnyFact() {
        #expect(Self.read(#"{"apps":{"mac":{"active":[{"front":true,"idle":1800},{"call":true},{"dark":false}]}}}"#) == Rules(
            apps: ["mac": Rules.App(active: [["idle": .within(1_800), "front": .isSo(true)], ["call": .isSo(true)], ["dark": .isSo(false)]])]
        ))
    }

    /// An entry with something in it that cannot be read never holds. Without that condition
    /// alone it would hold where it was not meant to.
    @Test(arguments: [#""now""#, "null", "1.5", "[]", "{}"])
    func conditionThatCannotBeReadCostsItsEntry(value: String) {
        #expect(Self.read(#"{"apps":{"mac":{"active":[{"front":\#(value),"idle":120},{"call":true}]}}}"#) == Rules(
            apps: ["mac": Rules.App(active: [["call": .isSo(true)]])]
        ))
    }

    @Test(arguments: ["1", "null", #""idle""#, #"["idle"]"#])
    func entryThatIsNoObjectIsLeftOut(value: String) {
        #expect(Self.read(#"{"apps":{"mac":{"active":[\#(value)]}}}"#) == Rules(apps: ["mac": Rules.App(active: [])]))
    }

    /// No list at all is left out, where an empty one says that the kind never counts.
    @Test(arguments: ["1", "null", "true", #"{"idle":120}"#])
    func activeThatIsNoListIsLeftOut(value: String) {
        #expect(Self.read(#"{"apps":{"mac":{"active":\#(value),"gone":1}}}"#) == Rules(apps: ["mac": Rules.App(gone: 1)]))
    }

    @Test func conditionsHaveALimit() {
        let four = (1...4).map { "\"f\($0)\":true" }.joined(separator: ",")
        let read = Self.read(#"{"apps":{"mac":{"active":[{\#(four),"f5":true},{\#(four)},{"a":1},{"b":1},{"c":1},{"d":1}]}}}"#)
        let entries = read?.apps?["mac"]?.active

        #expect(entries?.map(\.count) == [4, 1, 1, 1])
        #expect(entries?.last == ["c": .within(1)])
    }

    @Test func rulesHaveALength() {
        func rules(_ length: Int) -> Rules {
            Rules(states: ["done": Rules.State(seen: [String(repeating: "k", count: length): .never])])
        }

        let rest = CatalogSamples.line(rules(0)).utf8.count

        #expect(rules(Rules.maxLength - rest).fits)
        #expect(!rules(Rules.maxLength - rest + 1).fits)
    }
}
