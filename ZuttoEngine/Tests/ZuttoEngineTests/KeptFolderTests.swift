//
//  KeptFolderTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine

/// The files in a real folder, one of the test's own.
@MainActor
final class KeptFolderTests {
    private let top: URL
    private let kept: KeptFolder

    init() throws {
        top = FileManager.default.temporaryDirectory.appending(path: "zutto-engine-tests-\(UUID().uuidString)")
        kept = KeptFolder(folder: top.appending(path: "Zutto", directoryHint: .isDirectory))

        try FileManager.default.createDirectory(at: top, withIntermediateDirectories: false)
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: top.appending(path: "Zutto").path)
        try? FileManager.default.removeItem(at: top)
    }

    private var names: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: kept.folder.path)) ?? []).sorted()
    }

    @Test func aFileThatIsNotThereIsNoneAlsoWithoutItsFolder() throws {
        #expect(try kept.read(.machines) == nil)

        try kept.write(Data("a".utf8), to: .knownHosts)

        #expect(try kept.read(.machines) == nil)
    }

    @Test func aFileIsWrittenWholeInAFolderThatIsInNoBackup() throws {
        try kept.write(Data("first, and long".utf8), to: .machines)
        try kept.write(Data("second".utf8), to: .machines)

        #expect(try kept.read(.machines) == Data("second".utf8))
        #expect(names == ["machines.json"])
        #expect(try kept.folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    /// How the terminals look is in a file of its own, there once it was changed.
    @Test func howTheTerminalsLookIsWrittenAndRead() throws {
        #expect(try kept.readLook() == nil)

        LookKeeper(files: kept).set(textSize: 17)

        #expect(names == ["look.json"])
        #expect(try kept.readLook() == Data("{\"format\":1,\"text_size\":17}\n".utf8))
        #expect(LookKeeper(files: kept).textSize == 17)
        #expect(try kept.folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    @Test func aWriteThatFailsLeavesTheFileAsItWas() throws {
        try kept.write(Data("kept".utf8), to: .machines)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: kept.folder.path)

        #expect(throws: (any Error).self) {
            try kept.write(Data("lost".utf8), to: .machines)
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: kept.folder.path)

        #expect(try kept.read(.machines) == Data("kept".utf8))
        #expect(names == ["machines.json"])
    }

    @Test func aFolderThatCannotBeMadeFailsTheWrite() throws {
        try Data().write(to: kept.folder)

        #expect(throws: (any Error).self) {
            try kept.write(Data("lost".utf8), to: .machines)
        }
    }

    @Test func whatIsThereAndCannotBeReadIsAnErrorAndNotMissing() throws {
        try FileManager.default.createDirectory(at: kept.folder.appending(path: "machines.json"), withIntermediateDirectories: true)

        #expect(throws: (any Error).self) {
            try kept.read(.machines)
        }
    }

    @Test func theFilesOfMessagesAreInAFolderThatIsInNoBackup() throws {
        let files = kept.messageFiles
        let one = try files.keep(Data("one".utf8), id: UUID(), name: "a.png")
        let two = try files.keep(Data("two".utf8), id: UUID(), name: "b.txt")

        #expect(one.name == "a.png")
        #expect(try Data(contentsOf: one.file) == Data("one".utf8))
        #expect(try files.folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)

        files.tidy(keeping: [two.id])

        #expect(!files.has(one))
        #expect(files.has(two))

        files.remove(two)

        #expect(!files.has(two))
    }

    /// A new name needs no room, as a full disk has none.
    @Test func whatIsBehindIsReadAndSaysSoUntilItIsWrittenAnew() throws {
        try kept.markUnfinishedBehind()
        #expect(!kept.isUnfinishedBehind)

        try kept.writeUnfinished(Data("one".utf8))
        try kept.markUnfinishedBehind()

        #expect(kept.isUnfinishedBehind)
        #expect(try kept.readUnfinished() == Data("one".utf8))

        try kept.writeUnfinished(Data("two".utf8))

        #expect(!kept.isUnfinishedBehind)
        #expect(try kept.readUnfinished() == Data("two".utf8))
        #expect(names == ["unfinished.json"])
    }

    /// As when the app ended between writing the one and removing the other: the one that was
    /// written last counts, and is not behind.
    @Test func ofBothNamesTheOneThatWasWrittenAnewCounts() throws {
        try kept.writeUnfinished(Data("old".utf8))
        try kept.markUnfinishedBehind()
        try Data("new".utf8).write(to: kept.folder.appending(path: "unfinished.json"))

        #expect(names == ["unfinished-behind.json", "unfinished.json"])
        #expect(!kept.isUnfinishedBehind)
        #expect(try kept.readUnfinished() == Data("new".utf8))

        // Behind once more, it takes the place of the old one.
        try kept.markUnfinishedBehind()

        #expect(names == ["unfinished-behind.json"])
        #expect(try kept.readUnfinished() == Data("new".utf8))
    }

    /// Nothing else says whose the files are, so whoever tidies would delete them.
    @Test func whatWasNotFinishedIsSetAsideWithTheMessagesFiles() throws {
        try kept.setUnfinishedAside()

        #expect(names.isEmpty)

        for text in ["one", "two"] {
            try kept.writeUnfinished(Data(text.utf8))
            _ = try kept.messageFiles.keep(Data(text.utf8), id: UUID(), name: "a.png")
            try kept.setUnfinishedAside()
        }

        #expect(names == ["Messages.unreadable", "Messages.unreadable-2", "unfinished.json.unreadable", "unfinished.json.unreadable-2"])
        #expect(try kept.readUnfinished() == nil)

        let aside = kept.folder.appending(path: "Messages.unreadable-2")
        let file = try #require(FileManager.default.contentsOfDirectory(atPath: aside.path).first)

        #expect(try Data(contentsOf: aside.appending(path: file)) == Data("two".utf8))
    }

    @Test func aFileIsSetAsideUnderANameOfItsOwnAndNothingIsDeleted() throws {
        try kept.setAside(.machines)

        #expect(names.isEmpty)

        try kept.write(Data("one".utf8), to: .machines)
        try kept.setAside(.machines)
        try kept.write(Data("two".utf8), to: .machines)
        try kept.setAside(.machines)
        try kept.write(Data("three".utf8), to: .knownHosts)

        #expect(names == ["known-hosts.json", "machines.json.unreadable", "machines.json.unreadable-2"])
        #expect(try kept.read(.machines) == nil)
        #expect(try Data(contentsOf: kept.folder.appending(path: "machines.json.unreadable")) == Data("one".utf8))
        #expect(try Data(contentsOf: kept.folder.appending(path: "machines.json.unreadable-2")) == Data("two".utf8))
    }
}
