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
