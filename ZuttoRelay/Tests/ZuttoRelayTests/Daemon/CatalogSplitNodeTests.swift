//
//  CatalogSplitNodeTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A split's layout as a value: its panes in order, a pane taken out, and how it is
/// read, which a peer's broken or hostile line must not make recurse far.
struct CatalogSplitNodeTests {
    private typealias T = CatalogBench

    private static let layout = CatalogSplitNode.split(
        axis: .horizontal,
        ratio: 0.4,
        first: .pane(session: T.a1),
        second: .split(axis: .vertical, ratio: 0.5, first: .pane(session: T.a2), second: .pane(session: T.b1))
    )

    @Test func aRatioThatIsNoNumberIsKeptAsHalf() {
        #expect(CatalogSplitNode.keptRatio(.nan) == 0.5)
        #expect(CatalogSplitNode.keptRatio(.infinity) == 0.5)
        #expect(CatalogSplitNode.keptRatio(-.infinity) == 0.5)
    }

    @Test func panesAreInTheLayoutsOrder() {
        #expect(Self.layout.sessions == [T.a1, T.a2, T.b1])
    }

    @Test func aPaneTakenOutIsReplacedByItsSibling() {
        #expect(Self.layout.keeping { $0 != T.a2 } == T.side(T.a1, T.b1, ratio: 0.4))
        #expect(Self.layout.keeping { $0 != T.a1 } == .split(axis: .vertical, ratio: 0.5, first: .pane(session: T.a2), second: .pane(session: T.b1)))
        #expect(Self.layout.keeping { $0 == T.b1 } == .pane(session: T.b1))
        #expect(Self.layout.keeping { _ in false } == nil)
    }

    @Test func fieldsThatAreNotKnownAreSkipped() {
        let line = #"{"axis":"vertical","first":{"session":"\#(T.a1)","zoomed":true},"ratio":0.25,"second":{"session":"\#(T.a2)"},"later":[1]}"#

        #expect(CatalogSamples.read(CatalogSplitNode.self, line) == .split(axis: .vertical, ratio: 0.25, first: .pane(session: T.a1), second: .pane(session: T.a2)))
    }

    @Test(arguments: [
        #"{"axis":"diagonal","first":{"session":"x"},"ratio":0.5,"second":{"session":"y"}}"#,
        #"{"axis":"vertical","first":{"session":"x"},"second":{"session":"y"}}"#,
        #"{"axis":"vertical","first":{"session":"x"},"ratio":0.5}"#,
        #"{"session":7}"#,
        "{}",
    ])
    func layoutThatCannotBeReadIsNone(line: String) {
        #expect(CatalogSamples.read(CatalogSplitNode.self, line) == nil)
    }

    /// The deepest layout of the most panes is read, and so is one deeper, which
    /// the catalog refuses for its panes (`CatalogApplyingSplitsTests`).
    @Test func theDeepestLayoutOfTheMostPanesIsRead() {
        let sessions = (1...CatalogLimits.splitPanes + 1).map { "4E000000-0000-4000-8000-00000000000\($0)" }
        let deeper = T.chain(sessions)
        let request = CatalogRequest.split(id: 1, split: T.split, layout: deeper)

        #expect(CatalogSamples.read(CatalogRequest.self, CatalogSamples.line(request)) == request)
    }

    /// A line nested a thousand deep, or as deep as a line may be long, is no
    /// request, and reading it ends at once (`DaemonLine.deepest`): Foundation's
    /// reading would run out of a thread's stack first on Linux.
    @Test func requestNestedFarIsNoRequest() {
        #expect(CatalogSamples.read(CatalogRequest.self, Self.nested(1000)) == nil)
        #expect(CatalogSamples.read(CatalogRequest.self, Self.bracketed(DaemonLineReader.longLength / 2 - 64)) == nil)
    }

    /// A `split` whose layout is so many arrays, one in the other.
    static func bracketed(_ levels: Int) -> String {
        #"{"ask":"split","id":1,"split":"\#(T.split)","layout":"# + String(repeating: "[", count: levels) + String(repeating: "]", count: levels) + "}"
    }

    /// A `split` whose layout is nested so many levels deep.
    static func nested(_ levels: Int) -> String {
        let open = String(repeating: #"{"axis":"vertical","ratio":0.5,"second":{"session":"x"},"first":"#, count: levels)

        return #"{"ask":"split","id":1,"split":"\#(T.split)","layout":"# + open + #"{"session":"y"}"# + String(repeating: "}", count: levels) + "}"
    }
}
