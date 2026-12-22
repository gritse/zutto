//
//  CatalogFileTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The catalog on disk, in a folder of the test's own: written whole as one line,
/// read back, the one before kept, and never written over when what is there
/// cannot be read.
struct CatalogFileTests {
    private static let catalog = CatalogSamples.catalog(revision: 3)

    private static let line = #"{"folders":[],"format":3,"id":"\#(CatalogSamples.catalogID)","revision":3,"#
        + #""sessions":[\#(CatalogSamples.sessionLine)],"splits":[],"workspaces":[\#(CatalogSamples.workspaceLine)]}"# + "\n"

    private func file(in folder: TemporaryFolder) -> CatalogFile {
        CatalogFile(place: CatalogPlace(folder: folder.url.path + "/Zutto/Catalog"))
    }

    private func put(_ text: String, at path: String) throws {
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: URL(fileURLWithPath: path))
    }

    private func contents(of path: String) throws -> String {
        try String(contentsOfFile: path, encoding: .utf8)
    }

    @Test func noFileIsANewEmptyCatalogWithAnIdOfItsOwn() throws {
        let folder = try TemporaryFolder()
        let read = try file(in: folder).read()

        #expect(UUID(uuidString: read.id)?.uuidString == read.id)
        #expect(read.revision == 0)
        #expect(read.workspaces.isEmpty && read.sessions.isEmpty)
    }

    @Test func catalogIsWrittenAsItsLineAndReadBack() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)

        try file.write(Self.catalog)

        let attributes = try FileManager.default.attributesOfItem(atPath: file.place.file)

        #expect(try contents(of: file.place.file) == Self.line)
        #expect(try file.read() == Self.catalog)
        #expect(attributes[.posixPermissions] as? Int == 0o600)
    }

    @Test func writingKeepsTheCatalogBeforeAndLeavesNothingElse() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)
        var changed = Self.catalog

        try file.write(Self.catalog)
        changed.revision = 4
        try file.write(changed)

        #expect(try file.read() == changed)
        #expect(try contents(of: file.place.file + ".old") == Self.line)
        #expect(try FileManager.default.contentsOfDirectory(atPath: file.place.folder).sorted() == ["catalog.json", "catalog.json.old"])
    }

    /// What a write that a crash cut short left beside the catalog is written over.
    @Test func fileThatACrashLeftBesideIsWrittenOver() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)

        try put(#"{"format":1,"id":"#, at: file.place.file + ".new")
        try file.write(Self.catalog)

        #expect(try file.read() == Self.catalog)
        #expect(FileManager.default.fileExists(atPath: file.place.file + ".new") == false)
    }

    @Test(.enabled(if: getuid() != 0, "root writes into a folder it may not"))
    func folderThatCannotBeWrittenLeavesTheCatalogAsItWas() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)
        var changed = Self.catalog

        try file.write(Self.catalog)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: file.place.folder)

        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.place.folder)
        }

        changed.revision = 4

        #expect(throws: CatalogFile.Failure.cannotWrite(EACCES)) {
            try file.write(changed)
        }

        #expect(try contents(of: file.place.file) == Self.line)
        #expect(FileManager.default.fileExists(atPath: file.place.file + ".new") == false)
    }

    /// A folder that cannot be made says so, with the system's error, and names the
    /// catalog's folder in its reason.
    @Test(.enabled(if: getuid() != 0, "root writes into a folder it may not"))
    func folderThatCannotBeMadeSaysWhy() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)

        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.url.path)

        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.url.path)
        }

        #expect(throws: CatalogFile.Failure.cannotMakeFolder(EACCES)) {
            try file.write(Self.catalog)
        }

        let reason = CatalogFile.Failure.cannotMakeFolder(EACCES).reason(at: file.place)

        #expect(reason.contains(file.place.folder))
        #expect(reason.contains(String(cString: strerror(EACCES))))
    }

    @Test func fieldsThatAreNotKnownAreSkipped() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)
        let id = CatalogSamples.catalogID

        try put(#"{"format":1,"id":"\#(id)","revision":7,"workspaces":[],"sessions":[],"pins":[1],"later":{"a":1}}"#, at: file.place.file)

        #expect(try file.read() == Catalog(id: id, revision: 7))
    }

    @Test(arguments: ["", "{", "[]", #"{"id":"x","revision":7,"workspaces":[],"sessions":[]}"#, #"{"format":1,"revision":7,"workspaces":[],"sessions":[]}"#, #"{"format":"1"}"#])
    func fileThatCannotBeReadIsAnErrorAndIsNeverWrittenOver(text: String) throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)

        try put(text, at: file.place.file)

        #expect(throws: CatalogFile.Failure.unreadable) {
            try file.read()
        }

        #expect(throws: CatalogFile.Failure.unreadable) {
            try file.write(Self.catalog)
        }

        #expect(try contents(of: file.place.file) == text)
    }

    /// A newer agent's catalog is not lost to an older one.
    @Test func fileOfAnotherFormatIsAnErrorAndIsNeverWrittenOver() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)
        let text = #"{"format":4,"revision":9,"machines":[]}"#

        try put(text, at: file.place.file)

        #expect(throws: CatalogFile.Failure.unknownFormat(4)) {
            try file.read()
        }

        #expect(throws: CatalogFile.Failure.unknownFormat(4)) {
            try file.write(Self.catalog)
        }

        #expect(try contents(of: file.place.file) == text)
    }

    /// A catalog of 0.1.3's format has no splits and no folders, and one of
    /// 0.1.4's no folders; each is written in this one's at the next change.
    @Test(arguments: [
        #"{"format":1,"id":"\#(CatalogSamples.catalogID)","revision":3,"#
            + #""sessions":[\#(CatalogSamples.sessionLine)],"workspaces":[\#(CatalogSamples.workspaceLine)]}"# + "\n",
        #"{"format":2,"id":"\#(CatalogSamples.catalogID)","revision":3,"#
            + #""sessions":[\#(CatalogSamples.sessionLine)],"splits":[],"workspaces":[\#(CatalogSamples.workspaceLine)]}"# + "\n",
    ])
    func fileOfAFormatBeforeIsReadWithoutWhatCameLaterAndWrittenAnew(before: String) throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)

        try put(before, at: file.place.file)

        #expect(try file.read() == Self.catalog)

        try file.write(Self.catalog)

        #expect(try contents(of: file.place.file) == Self.line)
        #expect(try contents(of: file.place.file + ".old") == before)
    }

    @Test func splitsAreWrittenAndReadBack() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)
        var catalog = Self.catalog

        catalog.splits = [CatalogSamples.split]

        try file.write(catalog)

        #expect(try file.read() == catalog)
        #expect(try contents(of: file.place.file).contains(#""splits":[\#(CatalogSamples.splitLine)]"#))
    }

    @Test func foldersAreWrittenAndReadBack() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)
        let catalog = CatalogSamples.catalogWithFolders(revision: 3)

        try file.write(catalog)

        #expect(try file.read() == catalog)
        #expect(
            try contents(of: file.place.file)
                == #"{"folders":[\#(CatalogSamples.folderLine),\#(CatalogSamples.innerFolderLine)],"format":3,"id":"\#(CatalogSamples.catalogID)","order":\#(CatalogSamples.orderLine),"revision":3,"#
                + #""sessions":[\#(CatalogSamples.sessionLine)],"splits":[],"workspaces":[\#(CatalogSamples.workspaceInFolderLine)]}"# + "\n"
        )
    }

    /// A pre-release build of 0.1.6 wrote folders without an order: the workspaces come
    /// first then, as Zutto listed them, and the next change writes the order.
    @Test func aFileWithFoldersAndNoOrderHasTheWorkspacesFirst() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)

        try put(
            #"{"folders":[\#(CatalogSamples.folderLine)],"format":3,"id":"\#(CatalogSamples.catalogID)","revision":3,"#
                + #""sessions":[],"splits":[],"workspaces":[\#(CatalogSamples.workspaceLine)]}"# + "\n",
            at: file.place.file
        )

        let read = try file.read()

        #expect(read.siblings(in: nil) == [.workspace(CatalogSamples.workspace), .folder(CatalogSamples.folder)])

        try file.write(read)

        #expect(try contents(of: file.place.file).contains(#""order":["\#(CatalogSamples.workspaceID)","\#(CatalogSamples.folderID)"]"#))
        #expect(try file.read() == read)
    }
}
