//
//  ShownStoreTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile
import ZuttoTerminal

/// The demo is beside what the app has, and leaves nothing in it.
@MainActor
struct ShownStoreTests {
    private let own: ZuttoStore
    private let shown: ShownStore

    init() {
        own = ZuttoStore.preview(.firstLaunch)
        shown = ShownStore(own: .init(store: own, pictures: TerminalPictures(), drafts: MessageDrafts(own.messages)))
    }

    @Test func theAppBeginsWithItsOwnStore() {
        #expect(shown.shown.store === own)
        #expect(!ShownStore.ofThisApp.shown.store.isDemo)
    }

    @Test func theDemoIsAStoreOfItsOwnAndEachTimeAnother() throws {
        shown.tryDemo()

        let demo = shown.shown.store

        #expect(demo.isDemo && demo !== own)
        #expect(demo.machines.count == 2)

        // A second tap changes nothing.
        shown.tryDemo()
        #expect(shown.shown.store === demo)

        demo.remove(try #require(demo.machines.first).id)
        shown.leaveDemo()
        #expect(shown.shown.store === own)
        #expect(own.machines.isEmpty)

        shown.tryDemo()
        #expect(shown.shown.store !== demo)
        #expect(shown.shown.store.machines.count == 2)
    }

    @Test func whatIsWrittenInTheDemoIsNotInTheAppsFields() throws {
        shown.tryDemo()

        let demo = shown.shown
        let tab = try #require(demo.store.tabsWithNews.first)

        demo.drafts.write("a secret", in: tab.id)
        #expect(demo.drafts[tab.id].text == "a secret")

        shown.leaveDemo()
        #expect(shown.shown.drafts[tab.id].text.isEmpty)
        #expect(own.messages.inField(of: tab.id) == nil)
    }

    /// Nobody holds it any more, with whatever ran in it.
    @Test func theDemoGoesOnceItIsLeft() async throws {
        shown.tryDemo()

        weak let demo = shown.shown.store

        #expect(demo != nil)
        shown.leaveDemo()

        for _ in 0..<500 where demo != nil {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(demo == nil)
    }
}
