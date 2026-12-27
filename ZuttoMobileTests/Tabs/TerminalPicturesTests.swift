//
//  TerminalPicturesTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
@testable import ZuttoTerminal

/// The pictures of the terminals between two runs of the app.
@MainActor
final class TerminalPicturesTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    private let store = ZuttoStore.preview([
        PreviewMachine("Studio", items: [
            .workspace("Shop", tabs: [PreviewTab("zsh"), PreviewTab("make")]),
        ]),
        PreviewMachine("Attic", items: [
            .workspace("Notes", tabs: [PreviewTab("zsh")]),
        ]),
    ])

    isolated deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func pictureIsThereInTheNextRun() async throws {
        let tab = try tabs[0]

        await TerminalPictures(folder: folder).keep(Self.picture, of: tab).value

        let next = TerminalPictures(folder: folder)

        #expect(next[tab] == nil)

        await next.load(tab)

        #expect(next[tab] != nil)
    }

    @Test func pictureOfATabThatWasNotSeenIsNone() async throws {
        let pictures = TerminalPictures(folder: folder)

        await pictures.load(try tabs[0])

        #expect(try pictures[tabs[0]] == nil)
    }

    @Test func pictureIsLockedWithThePhoneAndNamesNothing() async throws {
        let tab = try tabs[0]

        await TerminalPictures(folder: folder).keep(Self.picture, of: tab).value

        let file = try #require(try files.first)

        #expect(!file.lastPathComponent.contains(tab.rawValue))

        #if !targetEnvironment(simulator)
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))

        #expect(attributes[.protectionKey] as? FileProtectionType == .complete)
        #endif
    }

    @Test func picturesOfClosedTabsGo() async throws {
        let pictures = TerminalPictures(folder: folder)

        for tab in try tabs {
            await pictures.keep(Self.picture, of: tab).value
        }

        let closed = try tabs[1]

        store.close(try #require(store.closingQuestion(for: closed)))
        await pictures.tidy(for: store.machines)

        let next = TerminalPictures(folder: folder)

        await next.load(closed)

        #expect(next[closed] == nil)
        #expect(try files.count == 2)
    }

    @Test func picturesOfARemovedMachineGo() async throws {
        let pictures = TerminalPictures(folder: folder)

        for tab in try tabs {
            await pictures.keep(Self.picture, of: tab).value
        }

        await pictures.tidy(for: [store.machines[0]])

        #expect(try files.count == 2)
    }

    /// A machine whose list is not known now, as right after the start, keeps its own.
    @Test func picturesOfAMachineWhoseTabsAreNotKnownStay() async throws {
        let tab = try tabs[0]

        await TerminalPictures(folder: folder).keep(Self.picture, of: tab).value
        await PictureFiles(folder: folder).tidy(keeping: [tab.machine: nil])

        #expect(try files.count == 1)
    }

    /// No machine is shown then, and none is gone.
    @Test func picturesStayWhileTheListOfMachinesCannotBeRead() async throws {
        let pictures = TerminalPictures(folder: folder)
        let unreadable = ZuttoStore.preview(.unreadableList)

        for tab in try tabs {
            await pictures.keep(Self.picture, of: tab).value
        }

        await pictures.tidy(in: unreadable)

        #expect(try files.count == 3)

        // The person began an empty list: now they are gone.
        unreadable.startOver()
        await pictures.tidy(in: unreadable)

        #expect(try files.isEmpty)
    }

    @Test func theOldestOfTooManyPicturesGo() async throws {
        let machine = store.machines[0].id
        let tabs = (0...PictureFiles.limit).map { WorkspaceTab.ID(machine: machine, session: "\($0)") }
        let files = PictureFiles(folder: folder)

        await files.write(Self.picture, of: tabs[0])

        // The others come within a moment: this one is from yesterday.
        let oldest = try #require(try self.files.first)

        try FileManager.default.setAttributes([.modificationDate: Date.now - 86400], ofItemAtPath: oldest.path(percentEncoded: false))

        for tab in tabs.dropFirst() {
            await files.write(Self.picture, of: tab)
        }

        await files.tidy(keeping: [machine: Set(tabs)])

        #expect(try self.files.count == PictureFiles.limit)
        #expect(await files.read(tabs[0]) == nil)
        #expect(await files.read(tabs[1]) != nil)
    }

    /// Each takes a few megabytes.
    @Test func onlyTheLastPicturesAreInMemory() throws {
        let machine = store.machines[0].id
        let tabs = (0...TerminalPictures.limit).map { WorkspaceTab.ID(machine: machine, session: "\($0)") }
        let pictures = TerminalPictures()

        for tab in tabs {
            pictures.keep(Self.picture, of: tab)
        }

        #expect(pictures[tabs[0]] == nil)
        #expect(tabs.dropFirst().allSatisfy { pictures[$0] != nil })
    }

    private var tabs: [WorkspaceTab.ID] {
        get throws {
            let all = store.machines.flatMap { $0.workspaces ?? [] }.flatMap(\.tabs).map(\.id)

            try #require(!all.isEmpty)

            return all
        }
    }

    private var files: [URL] {
        get throws {
            try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        }
    }

    private static var picture: UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 4, height: 8)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 8))
        }
    }
}
