//
//  StorageNoticeTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// What is said while the list of machines cannot be read, and what can be done about it.
@MainActor
struct StorageNoticeTests {
    @Test func listThatWasReadHasNone() {
        #expect(StorageNotice(.ready) == nil)
        #expect(StorageNotice(.notSaved) == nil)
    }

    /// It may be whole: nothing offers to set it aside.
    @Test func listThatIsNotHandedOutNowIsTriedAgain() {
        #expect(StorageNotice(.notReadableNow)?.action == .tryAgain)
    }

    @Test func brokenListAndOneOfANewerAppAreBegunAnewAndSayWhichTheyAre() throws {
        let broken = try #require(StorageNotice(.unreadable(isFromANewerApp: false)))
        let newer = try #require(StorageNotice(.unreadable(isFromANewerApp: true)))

        #expect(broken.action == .startOver)
        #expect(newer.action == .startOver)
        #expect(broken.text != newer.text)
    }
}
