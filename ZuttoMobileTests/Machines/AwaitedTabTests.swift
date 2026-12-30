//
//  AwaitedTabTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// Who is told that a tab was closed: whoever came for it by a notification, and never saw it.
@MainActor
struct AwaitedTabTests {
    private static let id = WorkspaceTab.ID(machine: Machine.ID(rawValue: "1"), session: "2")

    @Test func aTabThatIsGoneOnceItsListIsKnownWasClosed() {
        var tab = AwaitedTab(Self.id)

        var wasClosed = tab.look(at: .reconnecting(nil), isOpen: true)

        #expect(!wasClosed)
        #expect(tab.id == Self.id)

        // Its screen closes by itself, before or after that is seen.
        wasClosed = tab.look(at: .gone, isOpen: false)

        #expect(wasClosed)

        // Once.
        wasClosed = tab.look(at: .gone, isOpen: false)

        #expect(!wasClosed)
    }

    /// The person closes it themselves later.
    @Test(arguments: [nil, TerminalCover.opening(isSlow: false), .ended(.unknown), .shownElsewhere])
    func aTabThatWasThereIsAwaitedNoMore(cover: TerminalCover?) {
        var tab = AwaitedTab(Self.id)

        var wasClosed = tab.look(at: cover, isOpen: true)

        #expect(!wasClosed)

        wasClosed = tab.look(at: .gone, isOpen: true)

        #expect(!wasClosed)
    }

    @Test func whoLeftTheTabIsNotToldLater() {
        var tab = AwaitedTab(Self.id)

        var wasClosed = tab.look(at: .reconnecting(nil), isOpen: false)

        #expect(!wasClosed)

        wasClosed = tab.look(at: .gone, isOpen: false)

        #expect(!wasClosed)
    }

    @Test func withoutATabNothingIsAwaited() {
        var tab = AwaitedTab(nil)

        let wasClosed = tab.look(at: .gone, isOpen: true)

        #expect(!wasClosed)
    }
}
