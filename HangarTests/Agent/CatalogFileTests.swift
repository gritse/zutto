//
//  CatalogFileTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The catalog on disk, in a folder of the test's own: written whole and read back,
/// and never written over when what is there cannot be read.
struct CatalogFileTests {
    private static let workspace = CatalogWorkspace(id: "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F5", number: 1, name: "Work")

    private static let catalog = Catalog(
        revision: 3,
        workspaces: [workspace],
        sessions: [CatalogSession(id: "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7081", socket: "/t/hangar/8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7081", workspace: workspace.id)]
    )

    private func file(in folder: TemporaryFolder) -> CatalogFile {
        CatalogFile(place: CatalogPlace(folder: folder.url.path + "/Hangar/Catalog"))
    }

    private func put(_ text: String, into file: CatalogFile) throws {
        try FileManager.default.createDirectory(atPath: file.place.folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: URL(fileURLWithPath: file.place.file))
    }

    private func contents(of file: CatalogFile) throws -> String {
        try String(contentsOfFile: file.place.file, encoding: .utf8)
    }

    @Test func noFileIsAnEmptyCatalog() throws {
        let folder = try TemporaryFolder()

        #expect(try file(in: folder).read() == Catalog())
    }

    @Test func catalogIsWrittenWithItsFormatAndReadBack() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)

        try file.write(Self.catalog)

        let object = try #require(try JSONSerialization.jsonObject(with: Data(contents(of: file).utf8)) as? [String: Any])

        #expect(object["format"] as? Int == 1)
        #expect(object["revision"] as? Int == 3)
        #expect(try file.read() == Self.catalog)
    }

    @Test func writingReplacesTheFileAndLeavesNothingBeside() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)
        var changed = Self.catalog

        try file.write(Self.catalog)
        changed.revision = 4
        try file.write(changed)

        let attributes = try FileManager.default.attributesOfItem(atPath: file.place.file)

        #expect(try file.read() == changed)
        #expect(try FileManager.default.contentsOfDirectory(atPath: file.place.folder) == ["catalog.json"])
        #expect(attributes[.posixPermissions] as? Int == 0o600)
    }

    @Test func fieldsThatAreNotKnownAreSkipped() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)

        try put(#"{"format":1,"revision":7,"workspaces":[],"sessions":[],"pins":[1],"later":{"a":1}}"#, into: file)

        #expect(try file.read() == Catalog(revision: 7))
    }

    @Test(arguments: ["", "{", "[]", #"{"revision":7,"workspaces":[],"sessions":[]}"#, #"{"format":1,"revision":"7"}"#, #"{"format":"1"}"#])
    func fileThatCannotBeReadIsAnErrorAndIsNeverWrittenOver(text: String) throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)

        try put(text, into: file)

        #expect(throws: CatalogFile.Failure.unreadable) {
            try file.read()
        }

        #expect(throws: CatalogFile.Failure.unreadable) {
            try file.write(Self.catalog)
        }

        #expect(try contents(of: file) == text)
    }

    /// A newer agent's catalog is not lost to an older one.
    @Test func fileOfAnotherFormatIsAnErrorAndIsNeverWrittenOver() throws {
        let folder = try TemporaryFolder()
        let file = file(in: folder)
        let text = #"{"format":2,"revision":9,"machines":[]}"#

        try put(text, into: file)

        #expect(throws: CatalogFile.Failure.unknownFormat(2)) {
            try file.read()
        }

        #expect(throws: CatalogFile.Failure.unknownFormat(2)) {
            try file.write(Self.catalog)
        }

        #expect(try contents(of: file) == text)
    }
}
