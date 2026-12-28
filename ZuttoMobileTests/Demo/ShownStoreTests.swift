//
//  ShownStoreTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
import UIKit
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

    /// At once, and not only when nothing is on its way any more.
    @Test func theFilesOfTheDemoGoAsItIsLeft() throws {
        shown.tryDemo()

        let demo = shown.shown.store
        let kept = try demo.messages.files.keep(Data("a picture".utf8), id: UUID(), name: "a.png")

        #expect(FileManager.default.fileExists(atPath: kept.file.path))
        shown.leaveDemo()
        #expect(!FileManager.default.fileExists(atPath: kept.file.path))
    }

    /// The person leaves while a photo is on its way from iCloud, and it comes afterwards: nothing of it stays.
    @Test func aPhotoThatComesOnceTheDemoWasLeftLeavesNoFile() async throws {
        let store = ZuttoStore.demo()
        let tab = try #require(store.tabsWithNews.first)
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { $0.fill(CGRect(x: 0, y: 0, width: 40, height: 40)) }
        let (comes, coming) = AsyncStream.makeStream(of: Void.self)

        // As the system may, it does not heed that nobody waits any more.
        let drafts = MessageDrafts(store.messages) { _ in
            await Task.detached { for await _ in comes { break } }.value

            return .image(photo)
        }

        drafts.attach([.camera(photo)], to: tab.id)
        #expect(drafts[tab.id].preparing.count == 1)

        let stopping = Task { await drafts.stop() }

        try await Task.sleep(for: .milliseconds(50))
        coming.yield()
        await stopping.value

        #expect(drafts[tab.id].message == nil)
        #expect((try? FileManager.default.contentsOfDirectory(atPath: store.messages.files.folder.path)) ?? [] == [])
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
