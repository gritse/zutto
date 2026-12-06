//
//  SystemProgramFilesTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelayTestSupport

/// Whether the daemon's program is this app's is asked of the files, not of the
/// paths: `SystemProgramFiles`.
@MainActor
struct SystemProgramFilesTests {
    private let files = SystemProgramFiles()
    private let folder: TemporaryFolder
    private let program: String

    init() throws {
        folder = try TemporaryFolder()
        program = folder.url.path + "/Hangar"

        try #require(FileManager.default.createFile(atPath: program, contents: Data("one".utf8)))
    }

    @Test func pathIsTheSameFileAsItself() {
        #expect(files.isSameFile(program, program))
    }

    /// A link on the way, as `/tmp` is one, makes another path of the same file.
    @Test func linkToTheFileAndAPathThroughALinkedFolderAreTheSameFile() throws {
        let link = folder.url.path + "/link"
        let linkedFolder = folder.url.path + "-linked"

        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: program)
        try FileManager.default.createSymbolicLink(atPath: linkedFolder, withDestinationPath: folder.url.path)

        defer {
            try? FileManager.default.removeItem(atPath: linkedFolder)
        }

        #expect(files.isSameFile(program, link))
        #expect(files.isSameFile(linkedFolder + "/Hangar", program))
    }

    /// The same name in another case is the same file exactly where the disk finds
    /// the file by it, as a Mac's does unless it was set up otherwise.
    @Test func pathInAnotherCaseIsTheSameFileWhereTheDiskTakesItForOne() {
        let shouted = folder.url.path + "/HANGAR"

        #expect(files.isSameFile(program, shouted) == FileManager.default.fileExists(atPath: shouted))
    }

    /// Another file is another program, also with the same contents.
    @Test func anotherFileWithTheSameContentsIsNotTheSameFile() {
        let other = folder.url.path + "/Other"

        #expect(FileManager.default.createFile(atPath: other, contents: Data("one".utf8)))
        #expect(!files.isSameFile(program, other))
    }

    /// A moved app's daemon names the place its program was: nothing is there, and
    /// what is not there is the same file as nothing, not even as itself.
    @Test func pathThatLeadsToNothingIsTheSameFileAsNothing() {
        let gone = folder.url.path + "/moved/Hangar"

        #expect(!files.isSameFile(program, gone))
        #expect(!files.isSameFile(gone, program))
        #expect(!files.isSameFile(gone, gone))
    }
}
