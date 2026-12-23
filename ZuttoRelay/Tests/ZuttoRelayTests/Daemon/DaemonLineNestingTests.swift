//
//  DaemonLineNestingTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// A line nested deeper than any message is not read, counted outside its strings.
struct DaemonLineNestingTests {
    private static func nested(_ levels: Int) -> [UInt8] {
        Array((String(repeating: #"{"a":"#, count: levels) + "1" + String(repeating: "}", count: levels)).utf8)
    }

    @Test func aLineAsDeepAsTheMostIsReadAndOneLevelMoreIsNot() {
        #expect(!DaemonLine.isNestedTooDeep(Self.nested(DaemonLine.deepest)))
        #expect(DaemonLine.isNestedTooDeep(Self.nested(DaemonLine.deepest + 1)))
        #expect(DaemonLine.isNestedTooDeep(Array(String(repeating: "[", count: 100_000).utf8)))
    }

    /// Brackets in a name or a path are text, an escaped quote too.
    @Test func bracketsInsideStringsDoNotCount() {
        let text = String(repeating: "[{", count: 100)
        let line = #"{"ask":"rename","id":1,"name":"\"\#(text)\\","session":"x"}"#

        #expect(!DaemonLine.isNestedTooDeep(Array(line.utf8)))
        #expect(DaemonLine.decoded(CatalogRequest.self, from: Array(line.utf8))?.name == "\"" + text + "\\")
    }
}
